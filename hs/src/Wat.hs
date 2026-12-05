-- | Backend de WebAssembly em texto (WAT) para a forge.
--
-- @
--   forge wat prog.fg > prog.wat
--   wat2wasm prog.wat -o prog.wasm
--   node roda.mjs prog.wasm        -- ou: wasm-interp --host-print --run-all-exports
-- @
--
-- == Por que o backend se liga à AST, e não ao bytecode
--
-- Esta é a decisão de projeto do arquivo, e ela não é a via mais fácil: é a
-- única que funciona.
--
-- O bytecode do P01 é uma máquina de pilha, e o WebAssembly também é. A
-- tentação é traduzir instrução por instrução — @IPush@ para @i64.const@,
-- @IAdd@ para @i64.add@ — e por um tempo isso funciona.
--
-- Até chegar em @IJmp@ e @IJz@.
--
-- __O WebAssembly não tem salto arbitrário.__ Não existe @goto@. Só existem
-- @block@, @loop@, @if@ e @br@/@br_if@, que saltam para o fim de um bloco que
-- envolve o salto. É uma restrição deliberada da especificação: ela garante
-- que todo módulo tenha fluxo de controle redutível, o que permite validação
-- e compilação em uma passada.
--
-- Então traduzir o bytecode exigiria __reconstruir__ a estrutura de controle
-- que a geração de bytecode acabou de __destruir__ — o problema que os
-- compiladores para WASM chamam de /relooper/ ou /stackifier/, e que é um
-- algoritmo de verdade, não um detalhe.
--
-- A AST ainda __tem__ essa estrutura: @EIf@ é um @if@, e a recursão é
-- @call@. Ligar o backend aqui não evita o trabalho difícil por preguiça —
-- evita desfazer trabalho que não precisava ter sido feito.
--
-- == O que este backend cobre, e o que ele RECUSA
--
-- Cobre o subconjunto de __primeira ordem__: inteiros, booleanos,
-- comparações, @if@, @let@, sequência, e funções de topo com aridade fixa,
-- incluindo recursão simples e __mútua__ (o WASM permite referência adiante
-- dentro do módulo, então isso sai de graça).
--
-- __Recusa__, com mensagem citando o motivo:
--
--   * @ELam@ — lambda em qualquer posição;
--   * aplicação parcial ou excessiva de função de topo;
--   * @EVar@ de função usada como valor.
--
-- Os três precisam de closure, e closure em WASM precisa de @table@ +
-- @call_indirect@ + memória linear para o ambiente capturado. Isso é um
-- backend inteiro a mais, e afirmar que está feito seria falso.
--
-- A recusa __é verificada pela suíte__, e não só documentada: é a mesma
-- convenção que o projeto já usa em @tests/phase2@, onde @forge check@ aceita
-- e @forge build@ recusa. Uma limitação que ninguém testa é uma limitação que
-- se torna um defeito silencioso no dia em que o código mudar.
--
-- == E o @gc@ é identidade aqui, declaradamente
--
-- @gc n@ força uma coleta na VM do P01 e devolve @n@. Este backend não aloca
-- nada no heap — o subconjunto de primeira ordem não tem closure para
-- alocar — então não há o que coletar, e @gc@ compila para identidade.
--
-- Isso está dito aqui porque um @gc@ que silenciosamente não faz nada seria
-- exatamente o tipo de equivalência falsa que este projeto existe para evitar.
module Wat (compileWat) where

import Ast

import qualified Data.Map as M

-- | Ambiente: nome -> índice do local dentro da função atual.
type Env = M.Map String Int

-- | Aridade de cada função de topo.
type Tops = M.Map String Int

compileWat :: Program -> Either String String
compileWat prog = do
    let tops = M.fromList [(dName d, length (dParams d)) | d <- prog]
    mapM_ (checarMain tops) [()]
    corpos <- mapM (compDecl tops) prog
    pure $ unlines $
      [ "(module"
      , "  ;; `print` da forge tem tipo Int -> Int: imprime e DEVOLVE o valor."
      , "  ;; O `host.print` do wabt nao devolve nada, entao o involucro abaixo"
      , "  ;; reproduz a semantica da linguagem em vez de aproxima-la."
      , "  (import \"host\" \"print\" (func $host_print (param i64)))"
      , "  (func $print (param $x i64) (result i64)"
      , "    (call $host_print (local.get $x))"
      , "    (local.get $x))"
      , "  ;; `gc n` forca uma coleta na VM do P01 e devolve n. Aqui nao ha heap"
      , "  ;; -- o subconjunto de primeira ordem nao aloca closure -- entao gc e"
      , "  ;; identidade, e isso esta DITO e nao escondido."
      , "  (func $gc (param $x i64) (result i64)"
      , "    (local.get $x))"
      ] ++ concat corpos ++ [")"]
  where
    checarMain tops _
      | Just 0 <- M.lookup "main" tops = Right ()
      | Just n <- M.lookup "main" tops =
          Left $ "o backend WAT exige `main` sem parametros, e este tem " ++ show n
      | otherwise = Left "o backend WAT exige uma declaracao `main`"

-- | Uma função de topo.
compDecl :: Tops -> Decl -> Either String [String]
compDecl tops d = do
    let ps  = dParams d
        env = M.fromList (zip ps [0 ..])
        nLocais0 = length ps
    (corpo, nLocais) <- compExpr tops env nLocais0 (dBody d)
    let nome = watNome (dName d)
        parms = unwords ["(param i64)" | _ <- ps]
        -- `main` e exportada; as outras nao. Exportar tudo faria o
        -- `--run-all-exports` do wasm-interp chamar funcoes que esperam
        -- argumento, e a saida viraria ruido.
        expo = if dName d == "main" then " (export \"main\")" else ""
        extras = [ "    (local i64)" | _ <- [nLocais0 .. nLocais - 1] ]
    pure $
      [ "  (func " ++ nome ++ expo
        ++ (if null parms then "" else " " ++ parms)
        ++ " (result i64)" ]
      ++ extras
      ++ map ("    " ++) corpo
      ++ [ "  )" ]

watNome :: String -> String
watNome n = "$" ++ concatMap esc n
  where esc c | c `elem` ("'$" :: String) = "_"
              | otherwise = [c]

-- | Compila uma expressão. Devolve as linhas e o total de locais usados.
--
-- O WAT e gerado em forma DOBRADA (s-expressao) e nao em forma de pilha. As
-- duas sao equivalentes, mas a dobrada torna um erro de aridade um erro de
-- SINTAXE que o `wat2wasm` recusa, em vez de um desequilibrio de pilha que
-- so aparece na validacao -- e a mensagem aponta o lugar certo.
compExpr :: Tops -> Env -> Int -> Expr -> Either String ([String], Int)
compExpr tops env n expr = case expr of
  ELit (LInt i)  -> Right (["(i64.const " ++ show i ++ ")"], n)
  ELit (LBool b) -> Right (["(i64.const " ++ (if b then "1" else "0") ++ ")"], n)

  EVar x
    | Just i <- M.lookup x env -> Right (["(local.get " ++ show i ++ ")"], n)
    | Just 0 <- M.lookup x tops -> Right (["(call " ++ watNome x ++ ")"], n)
    | Just k <- M.lookup x tops ->
        Left $ "o backend WAT nao suporta usar a funcao `" ++ x ++ "` (aridade "
               ++ show k ++ ") como VALOR: isso precisa de closure, que precisa "
               ++ "de table + call_indirect. Use `forge build` para o bytecode do P01."
    | x `elem` ["print", "gc"] ->
        Left $ "o backend WAT nao suporta o builtin `" ++ x ++ "` como VALOR, "
               ++ "so aplicado: `" ++ x ++ " e`."
    | otherwise -> Left $ "nome livre no backend WAT: " ++ x

  ENeg e -> do
    (c, n') <- compExpr tops env n e
    Right (["(i64.sub (i64.const 0)"] ++ ident c ++ [")"], n')

  EBin op a b -> do
    (ca, n1) <- compExpr tops env n a
    (cb, n2) <- compExpr tops env n1 b
    -- `watOp` devolve PREFIXO e SUFIXO, e nao so o nome da instrucao.
    --
    -- A primeira versao devolvia uma string unica e `EBin` fechava um
    -- parentese. As comparacoes precisam de DOIS -- elas sao
    -- `(i64.extend_i32_u (i64.lt_s a b))` -- e o modulo sairia desbalanceado
    -- em todo programa com comparacao, o que e todo programa com `if`.
    --
    -- Peguei isso lendo o proprio codigo antes de compilar. O `wat2wasm`
    -- tambem teria pegado, mas o sintoma seria um erro de parentese numa
    -- linha gerada, e nao a causa.
    let (pre, pos) = watOp op
    Right ([ pre ] ++ ident ca ++ ident cb ++ [ pos ], n2)

  EIf c t e -> do
    (cc, n1) <- compExpr tops env n c
    (ct, n2) <- compExpr tops env n1 t
    (ce, n3) <- compExpr tops env n2 e
    Right ( [ "(if (result i64)" ]
            ++ ident ([ "(i64.ne" ] ++ ident cc ++ [ "  (i64.const 0))" ])
            ++ [ "  (then" ] ++ map ("    " ++) ct ++ [ "  )" ]
            ++ [ "  (else" ] ++ map ("    " ++) ce ++ [ "  )" ]
            ++ [ ")" ]
          , n3 )

  ESeq a b -> do
    (ca, n1) <- compExpr tops env n a
    (cb, n2) <- compExpr tops env n1 b
    -- `drop` e obrigatorio: toda expressao da forge tem valor, e o WASM
    -- recusa um valor deixado na pilha no fim de um bloco. O `;` da linguagem
    -- descarta de proposito, e aqui isso vira uma instrucao explicita.
    Right (["(drop"] ++ ident ca ++ [")"] ++ cb, n2)

  ELet False x rhs corpo -> do
    (crhs, n1) <- compExpr tops env n rhs
    let slot = n1
        env' = M.insert x slot env     -- sombreia, se ja existia
    (ccorpo, n2) <- compExpr tops env' (n1 + 1) corpo
    Right ( [ "(local.set " ++ show slot ] ++ ident crhs ++ [ ")" ] ++ ccorpo
          , n2 )

  ELet True x _ _ ->
    Left $ "o backend WAT nao suporta `let rec` local (`" ++ x
           ++ "`): e a mesma limitacao da Fase 2 no backend de bytecode."

  ELam _ _ ->
    Left $ "o backend WAT nao suporta lambda: closure precisa de table + "
           ++ "call_indirect + memoria linear para o ambiente capturado. "
           ++ "Use `forge build` para o bytecode do P01, que suporta."

  EApp{} -> compApp tops env n expr

-- | Aplicação: achata a cadeia e exige aridade exata.
compApp :: Tops -> Env -> Int -> Expr -> Either String ([String], Int)
compApp tops env n e0 = do
    let (f, args) = achata e0 []
    case f of
      EVar x
        -- Casamento de padrao em vez de `head`: com -Wall o `head` gera
        -- aviso de funcao parcial, e aqui ele seria parcial de verdade --
        -- `args` pode ser vazio se alguem escrever `print` sem argumento.
        | x `elem` ["print", "gc"] -> case args of
            [a] -> do
              (ca, n1) <- compExpr tops env n a
              Right (["(call " ++ watNome x] ++ ident ca ++ [")"], n1)
            _   -> Left $ "`" ++ x ++ "` recebe exatamente um argumento, e recebeu "
                          ++ show (length args)
        | Just k <- M.lookup x tops ->
            if k == length args
              then do
                (cs, n') <- compArgs tops env n args
                Right (["(call " ++ watNome x] ++ concatMap ident cs ++ [")"], n')
              else Left $ "o backend WAT exige aplicacao SATURADA: `" ++ x
                          ++ "` tem aridade " ++ show k ++ " e recebeu "
                          ++ show (length args) ++ " argumento(s). Aplicacao "
                          ++ "parcial precisa de closure."
        | Just _ <- M.lookup x env ->
            Left $ "o backend WAT nao suporta chamar o local `" ++ x
                   ++ "`: isso e chamada indireta, que precisa de table."
        | otherwise -> Left $ "nome livre aplicado no backend WAT: " ++ x
      _ -> Left "o backend WAT so aplica nomes de topo e builtins, nao expressoes."
  where
    achata (EApp g a) acc = achata g (a : acc)
    achata g acc = (g, acc)

compArgs :: Tops -> Env -> Int -> [Expr] -> Either String ([[String]], Int)
compArgs _ _ n [] = Right ([], n)
compArgs tops env n (a : as) = do
    (c, n1) <- compExpr tops env n a
    (cs, n2) <- compArgs tops env n1 as
    Right (c : cs, n2)

ident :: [String] -> [String]
ident = map ("  " ++)

-- | Operadores. As comparações devolvem @i32@ no WASM, e a forge trabalha com
-- @i64@ em tudo — então cada uma é estendida de volta. Sem isso o módulo nem
-- valida, o que é melhor que silenciosamente truncar.
-- | Operadores, como par (prefixo, sufixo).
--
-- As comparacoes devolvem @i32@ no WASM, e a forge trabalha com @i64@ em
-- tudo -- entao cada uma e estendida de volta, e por isso o sufixo delas tem
-- dois parenteses. Sem a extensao o modulo nem valida, o que e melhor que
-- silenciosamente truncar.
watOp :: BinOp -> (String, String)
watOp op = case op of
  Add -> ("(i64.add",  ")")
  Sub -> ("(i64.sub",  ")")
  Mul -> ("(i64.mul",  ")")
  -- `div_s` e `rem_s` TRAVAM (trap) em divisao por zero, enquanto a VM do P01
  -- tem comportamento proprio. Nenhum programa da suite divide por zero, e
  -- essa diferenca esta REGISTRADA em vez de descoberta depois: as duas
  -- implementacoes nao sao equivalentes nesse ponto, e dizer que sao seria
  -- falso.
  Div -> ("(i64.div_s", ")")
  Mod -> ("(i64.rem_s", ")")
  Lt  -> ("(i64.extend_i32_u (i64.lt_s", "))")
  Le  -> ("(i64.extend_i32_u (i64.le_s", "))")
  Gt  -> ("(i64.extend_i32_u (i64.gt_s", "))")
  Ge  -> ("(i64.extend_i32_u (i64.ge_s", "))")
  Eq  -> ("(i64.extend_i32_u (i64.eq",   "))")
  Ne  -> ("(i64.extend_i32_u (i64.ne",   "))")
