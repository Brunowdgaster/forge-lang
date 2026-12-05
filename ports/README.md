# Portes do verificador de tipos

O mesmo Algoritmo W em **nove linguagens** — Haskell (a referência), OCaml,
F#, **Standard ML**, **Prolog**, **Racket**, **Common Lisp**, **Clojure** e **Emacs Lisp** — com saída
**byte a byte idêntica** nos 23 casos de `tests/`.

```
bash ports/verifica.sh            # 23 casos × 10 portes contra a referência
bash ports/verifica.sh sml        # só esse
```

As quatro primeiras são da família ML e têm inferência própria. As três
últimas **não**, e cada porte entrou para responder uma pergunta diferente:

| porte | família | o que ele responde |
|---|---|---|
| OCaml, F# | ML | o algoritmo se escreve igual numa linguagem irmã? |
| **Standard ML** | ML, **o ancestral** | o que as gerações seguintes acrescentaram? |
| **Prolog** | lógica | unificação nativa ajuda? (**não** — ver abaixo) |
| **Racket** | Lisp, dinâmica | quanto do algoritmo depende do sistema de tipos de quem o escreve? |
| **Common Lisp** | Lisp, **sem `match`** | quanto custa não ter casamento de padrão? |
| **Clojure** | Lisp, **JVM sem TCO** | o que um runtime sem eliminação de chamada de cauda cobra? |
| **Emacs Lisp** | Lisp, **escopo dinâmico** | o que muda quando um `let` de uma função alcança outra? |

### Emacs Lisp: o limite mais apertado, e uma classe de caractere que mente

Três restrições que **nenhuma das outras oito linguagens tem**, todas medidas:

**1. O limite de recursão é um número, e ele é baixo.**

| | |
|---|---|
| `max-lisp-eval-depth` declarado | **1600** |
| referência Haskell, 20 000 encadeados | ok |
| **porte Emacs Lisp** | aguenta **208**, estoura em **224** |
| porte Clojure, para comparar | 960 / 1024 |
| maior caso de `tests/` | **8** |

Folga de **26×** — contra 120× do Clojure. É a mais apertada de todos os
portes, e é *conhecida*.

E o estouro é **capturável**: `excessive-lisp-nesting` é um erro Lisp comum,
não a morte do processo. O porte **poderia** elevar o limite e tentar de novo;
não faz isso de propósito, porque um porte que esconde o próprio limite não
responde a pergunta pela qual está aqui.

**2. `defvar` tem escopo dinâmico mesmo com `lexical-binding: t`.**

```elisp
(defvar dinamica 1)
(defun le-dinamica () dinamica)
(let ((dinamica 2)) (le-dinamica))   ;; => 2
```

Um `let` numa função mudou o que **outra função leu**. Em qualquer um dos
outros oito portes isso é impossível.

Aqui isso é usado **de propósito**: o contador de variáveis frescas é um
`defvar`, e o reinício é `(let ((forge--contador 0)) ...)` em vez da mutação
`(reset! contador 0)` do Clojure — o valor antigo volta sozinho, nada foi
mutado. **A conveniência e o risco são o mesmo mecanismo.**

**3. Um único espaço de nomes global.** Sem módulos, um `(defun fresh ...)`
competiria com qualquer `fresh` de qualquer pacote carregado. Daí o prefixo
`forge--` em todo nome.

### O achado: `[[:space:]]` não casa com nova linha

O porte recusou o primeiro arquivo com `caractere inesperado ` — a mensagem
parecia truncada, e não estava: o caractere era o **fim de linha**, que
imprime vazio.

| `[[:space:]]` contra | |
|---|---|
| nova linha | **nil** |
| retorno de carro | **nil** |
| espaço | 0 |
| tabulação | 0 |

Em Emacs Lisp essa classe é definida pela **tabela de sintaxe do buffer
atual**, não pelo POSIX. A classe que todo outro regex do mundo trata como
"qualquer espaço" aqui **exclui justamente o separador mais comum** — e o
significado depende do estado do programa.

> **E o `-Q` é requisito de correção, não otimização.** Sem ele esta
> instalação carrega `/etc/emacs/site-start.d/50erlang-mode.el` e companhia, e
> eles **imprimem `Loading ...` em stdout** — quebrando a comparação byte a
> byte antes de qualquer questão de tipos, com um sintoma que parece erro do
> porte e é configuração do sistema.

### Por que ele é o mais longo, e por que isso NÃO é culpa da linguagem

| | linhas |
|---|---|
| **Emacs Lisp** | **472** |
| Common Lisp | 415 |
| Racket | 397 |
| Clojure | 349 |

Seria cômodo dizer "Emacs Lisp não tem casamento de padrão". **Seria falso:**
`pcase` está no núcleo do Emacs e teria encurtado isto bastante.

As 472 linhas são **minha escolha** de despachar com `cond` + `eq` sobre a
etiqueta e acessar campos com `nth`, espelhando a forma do porte Clojure. A
pergunta "quanto custa não ter `match`" já é a do **Common Lisp**; repeti-la
aqui seria inventar uma limitação que esta linguagem não tem.

### Clojure: o porte mais curto, e o único com um limite medido

O Clojure entrou por último, e com duas restrições que **nenhuma das outras
sete linguagens tem**:

**1. A JVM não elimina chamada de cauda.** E o Clojure não finge que elimina:
`recur` é explícito e só funciona em posição de cauda. O porte é o único onde
"escrever o algoritmo naturalmente" encontra uma parede — e o
[`limite.sh`](clojure/limite.sh) mede **onde** ela está:

| | |
|---|---|
| referência em Haskell, 20 000 expressões encadeadas | **ok** |
| porte em Clojure | aguenta **960**, estoura em **1024** |
| maior caso de `tests/` | **8** |

A folga real é de **120×**. É confortável — e agora é **conhecida** em vez de
presumida.

> **O número que eu escrevi primeiro estava errado.** Medi o limite bruto de
> quadros da JVM (entre 4968 e 5000, com uma função de um quadro por nível) e
> transportei o número para o comentário do porte como "estoura com 6000".
>
> O limite real é **cinco vezes menor**, porque o parser gasta vários quadros
> por nível da linguagem: `parse-expr` → `parse-seq` → `parse-cmp` →
> `parse-add` → `parse-mul` → `parse-unaria` → `parse-app` → `parse-atomo`.
>
> Era a mesma **medição**, aplicada ao problema errado.

**2. Mutação é explícita e desencorajada.** O porte Racket usa uma `box` para
o contador de variáveis frescas. Em Clojure o equivalente é um `atom`, que é
*thread-safe* — uma garantia que aqui não serve para nada, porque o programa é
sequencial. A alternativa purista (passar o contador como terceiro valor de
retorno) faria cada chamada desempacotar três coisas em vez de duas; o Haskell
esconde isso numa `StateT Int`, e Clojure não tem mônada de estado na
biblioteca padrão.

### E ele é o mais curto porque não declara nada

| | linhas |
|---|---|
| Common Lisp | 415 |
| Racket | 397 |
| **Emacs Lisp** | **472** |
| **Clojure** | **349** |

São **48 linhas menos que o Racket**, e a causa é exatamente o que se perde: o
Racket declara doze `struct` para a AST e os tipos; o Clojure usa **mapas com
`:tag`** e não declara nada.

`clojure.core.match` é biblioteca externa e este projeto não baixa nada, então
o despacho é `case` sobre `:tag`, com desestruturação de mapa recuperando parte
da legibilidade. **O que se perde é a verificação de aridade do padrão**: um
`:tag` escrito errado não é erro — cai no `case` default.

A concisão e a rede de segurança ausente são **o mesmo fato**.

### As linhas de código, e o resultado que não estava previsto

| | linhas |
|---|---|
| **Standard ML** | **497** |
| F# | 496 |
| Haskell (`Infer`+`Types`+`Parser`+`Lexer`) | 494 |
| OCaml | 468 |
| **Clojure** | **349** |
| **Common Lisp** | **415** |
| **Racket** | **397** |
| **Prolog** | **338** |

*(sem comentários nem linhas vazias; os quatro últimos incluem `check`, `types`
e `version`)*

**Os quatro dialetos de ML ficam dentro de 29 linhas um do outro** — SML 497,
F# 496, Haskell 494, OCaml 468. Uma faixa de 6 %, para um algoritmo de 500
linhas escrito quatro vezes.

E os três primeiros estão dentro de **três linhas**.

Isso não era o resultado esperado. Standard ML é de 1983, Haskell de 1990,
OCaml de 1996, F# de 2005 — e a diferença entre eles, para escrever
Hindley-Milner, é **ruído de formatação**. O que as gerações seguintes
acrescentaram (classes de tipo, mônadas, objetos, interoperação com .NET) não
muda o tamanho deste problema, porque o problema é exatamente aquele para o
qual a família foi desenhada.

A diferença real aparece nas três últimas linhas da tabela, e é de **78 a 159
linhas**: o que se economiza é a declaração dos tipos de dados e das
assinaturas. Nenhuma das dinâmicas economiza na *lógica* — as 11 regras de
inferência têm a mesma forma em todas as sete.

### E a comparação mais informativa da tabela é entre os dois Lisps

Racket e Common Lisp são a mesma família, com a mesma AST e a mesma estrutura
de inferência. A **única** diferença de desenho entre os dois portes é que
Racket tem `racket/match` e **ANSI Common Lisp não tem casamento de padrão
nenhum**.

A diferença medida: **18 linhas**, 4,5 %.

Eu esperava mais. Escrever `(e-app-f e)` e `(e-app-a e)` onde o Racket escreve
`[(e-app f a) ...]` parecia que ia custar caro, e custa — **em legibilidade, não
em volume.** A regra de aplicação em Common Lisp é:

```lisp
(e-app
 (multiple-value-bind (s1 tf) (infer env (e-app-f e))
   (multiple-value-bind (s2 ta) (infer (apply-env s1 env) (e-app-a e))
     ...
```

e em Racket:

```racket
[(e-app f a)
 (define-values (s1 tf) (infer env f))
 (define-values (s2 ta) (infer (apply-env s1 env) a))
 ...
```

O campo aparece duas vezes no primeiro (`e-app-f e`) e uma no segundo (`f`). É
a mesma informação escrita com mais cerimônia, e o número confirma que a
cerimônia é barata em linhas.

**Mas a exaustividade muda de natureza**, e aí a diferença não é cosmética:

| | quando um construtor não é tratado |
|---|---|
| Haskell | **erro de compilação** (`-Wincomplete-patterns`) |
| Common Lisp (`etypecase`) | `type-error` em execução, no caso de teste que o exercitar |
| Racket (`match`) | falha de padrão em execução — **ou cai no `_`, se houver** |

O `etypecase` é melhor que o `match` aqui: ele **não tem curinga**, então
esquecer um ramo é sempre um erro, nunca um silêncio.

As três seções seguintes contam o que cada porte não-ML ensinou.

## O porte em Standard ML, e a palavra reservada mais mesquinha do diretório

O porte compilou de primeira no sentido que importa — os 23 casos bateram sem
nenhum ajuste de lógica. O que não compilou foi o arquivo, por uma razão de
três caracteres:

```
Error: forge-check.sml 253.24-253.24.
  Syntax error: inserting  ASTERISK.
```

**`op` é palavra reservada em SML.** É o prefixo que transforma um operador
infixo em função (`op +`, `op ::`), e eu a usei como nome de variável para o
operador binário da AST — `EBin (op, a, b)`.

A mensagem é um primor de inutilidade: o compilador esperava um `*` porque,
depois de `op`, a gramática espera um **operador**, e `,` não é um. Ela aponta
a coluna 24 da linha 253, onde não há nada de errado, e não menciona palavra
reservada em lugar nenhum.

Em OCaml e F#, `op` é identificador comum. É a diferença mais mesquinha entre
os três dialetos, e a única que impediu o arquivo de compilar.

### E a biblioteca padrão é a mais enxuta das quatro

Não há `List.sort_uniq` (OCaml tem), não há `filter_map`, e não há `Set` para
strings sem instanciar um functor. Este porte ordena e desduplica à mão, com
uma ordenação por inserção — que basta, porque as listas reais têm dois ou três
elementos.

Vale notar o que isso **não** custou: as ~15 linhas de biblioteca
reimplementada são menos que a diferença entre SML (497) e OCaml (468), então a
biblioteca menor não é o que explica a diferença. O que explica é a sintaxe:
`let ... in ... end` contra `let ... in`, e a ausência de açúcar para
`fun f (a, b) =` com casamento aninhado.

## O porte em Common Lisp, e a armadilha de `assoc`

O achado principal está na tabela acima: não ter casamento de padrão custa 18
linhas e muita cerimônia.

O que **não** estava previsto foi `assoc`:

```lisp
(assoc "x" '(("x" . 1)))                  ; => NIL
(assoc "x" '(("x" . 1)) :test #'string=)  ; => ("x" . 1)
```

`assoc` usa `eql` por padrão, e `eql` em strings compara **identidade de
objeto**, não conteúdo — medido:

```lisp
(eql "x" "x")              ; => NIL   (duas strings de mesmo conteúdo)
(let ((s "x")) (eql s s))  ; => T     (a mesma string)
```

Se o porte não passasse `:test`, o sintoma seria `variavel nao definida` para
**todas** as variáveis — um erro que parece de lógica do algoritmo e é de
comparação de chaves.

**Para ser exato: eu não caí nessa.** O arquivo foi escrito com `:test
#'string=` desde o início, porque é um comportamento que eu já conhecia. Está
documentado aqui com a medição ao lado por ser o tipo de detalhe que não
aparece em nenhuma descrição do Algoritmo W e que decide se ele funciona — não
porque tenha custado uma depuração.

Toda busca de ambiente e de substituição neste porte passa `:test #'string=`.

### E o que Common Lisp dá de melhor que todos os outros cinco

O **sistema de condições**. O erro deste porte é uma condição de verdade
(`define-condition`), e o `handler-case` que acrescenta `em 'nome':` **trata**
a condição e sinaliza uma nova com o contexto.

A diferença é invisível neste programa, porque o `handler-case` desfaz a pilha
como um `try/catch` qualquer. Mas um `handler-bind` com `restart-case`
permitiria **retomar a inferência da declaração seguinte sem desfazer a
pilha** — reportar o erro de `main` e continuar verificando o resto do
programa, com o estado intacto.

Nenhuma das outras cinco linguagens tem isso. É o único recurso deste
diretório que não tem equivalente nas outras, e ele está documentado aqui sem
ser usado — porque usá-lo mudaria a saída, e a saída é o contrato.

## O porte em Racket, e o defeito silencioso que ele me ensinou

Racket é a primeira linguagem **dinamicamente tipada** aqui, e a pergunta que
ela responde é concreta: *quanto do Algoritmo W é sustentado pelo sistema de
tipos de quem o escreve, e quanto é só a estrutura do algoritmo?*

**A estrutura sobrevive inteira.** As 11 regras de inferência saíram com a
mesma forma do Haskell, com `define-values` no lugar do `do`, e o porte ficou
**20 % mais curto** (397 contra 494) — quase todo o ganho em não declarar
tipos de dados nem assinaturas.

### O que se perde é a rede, e eu caí nela na primeira execução

As structs da AST chamavam-se `var` e `app`. **As duas são formas de padrão do
`racket/match`.** O resultado, medido numa sonda de nove linhas:

```racket
(struct var (nome) #:transparent)

(match (seq (var "x") (var "y"))
  [(var x)   (format "CASOU -- x = ~a" x)]
  [(seq a b) "o correto"])

;; => CASOU -- x = #(struct:seq #(struct:var x) #(struct:var y))
```

O `(var id)` do `match` **liga `id` ao valor inteiro** — é a forma de ligar uma
variável sem ambiguidade com palavras-chave de padrão. Ela sombreou a struct, e
o terceiro ramo do `match` virou um **curinga** onde eu havia escrito um teste
de tipo. Toda expressão que não fosse literal passou a ser tratada como
referência a variável.

O sintoma foi:

```
forge: erro de tipo: em 'main': variavel nao definida: #(struct:seq #(struct:app ...
```

A mensagem é da **minha** regra de variável não definida, aplicada a uma
expressão que nunca deveria ter chegado nela. Ela não menciona `match`, nem
padrão, nem sombreamento.

> **Em Haskell isso não acontece.** Um construtor que colidisse seria erro de
> nome, e um `case` com ramo inalcançável é avisado por
> `-Woverlapping-patterns`. Aqui o compilador não tem como saber que eu quis a
> struct e não a forma de padrão: as duas se escrevem igual.

A correção foi prefixar as structs de expressão com `e-`. E a lista que eu
gostaria de ter lido antes está no topo do arquivo:

```
app  var  struct  and  or  not  list  list*  vector  cons  box
quote  quasiquote  ?  regexp  pregexp  hash-table  list-no-order
```

Qualquer struct com um desses nomes vira um padrão com outro significado, **sem
aviso**.

### E o que Racket deu em troca

`match` com padrões aninhados, e a simetria de Lisp entre construir e
desconstruir: o `(e-app f a)` do padrão é o mesmo texto que o `(e-app f a)` do
construtor. Em Haskell também, mas aqui vale notar que foi exatamente essa
simetria que criou a armadilha acima — a mesma propriedade que torna o código
curto é a que deixa o sombreamento invisível.

## O porte em Prolog, e a armadilha que eu esperava ser atalho

A expectativa era óbvia: o Algoritmo W **é** unificação, unificação é a
operação primitiva de Prolog, então o porte deveria ser quase transcrever as
regras de tipo.

**A expectativa estava errada por dois motivos independentes**, e os dois são
mais interessantes que o atalho que eu esperava.

### 1. A unificação de Prolog é a errada para isto

```prolog
?- X = f(X).
X = f(f(f(f(f(f(f(f(f(f(...)))))))))).
```

O `=/2` **não faz teste de ocorrência**. Ele aceita `t0 = t0 -> t1` e constrói
um termo cíclico — que é exatamente o erro que `tests/err/tipo_infinito.fg`
existe para pegar, e que o `Types.hs` detecta à mão:

```haskell
| v `S.member` ftv t = Left $ "tipo infinito: " ++ v ++ " ocorre em " ++ ...
```

O ISO Prolog tem `unify_with_occurs_check/2`, que faz a coisa certa. **Não é o
padrão**, e a razão é desempenho: o teste é O(tamanho do termo) a cada ligação.

> Prolog dá unificação de graça, mas **a variante que um verificador de tipos
> precisa tem de ser pedida por nome.** Quem escrever um inferidor com `=/2`
> terá um programa que aceita `\x -> x x` e trava ao imprimir o resultado.

### 2. E mesmo a variante certa não serve aqui

O porte **não usa** a unificação de Prolog. As substituições são explícitas,
listas de `Var-Tipo`, espelhando o `Types.hs` linha a linha. A decisão é
deliberada:

* o contrato exige que `t0`, `t1`, `t2` apareçam na **mesma ordem** que o
  Haskell gera, e essa ordem vem de um contador de estado (`StateT Int`)
  percorrido numa sequência precisa. Com variáveis Prolog, a identidade de
  cada uma é do motor — nomeá-las na ordem certa exigiria reconstruir o
  contador de qualquer forma;
* e o `composeSubst` do Haskell tem uma **ordem de composição** que a
  unificação destrutiva de Prolog não expressa. `composeSubst s1 s2` aplica
  s2 e depois s1, com `M.union` *left-biased*; o motor de Prolog liga
  variáveis e não compõe mapas.

### O que Prolog contribuiu de verdade: o parser

É o porte mais curto dos quatro (338 linhas, um terço menos que a referência),
e o ganho está quase todo no parser. As DCG **são** a gramática:

```prolog
expr(E) --> [kw(if)], !, expr(C), [kw(then)], expr(A), [kw(else)], expr(B),
            { E = if(C, A, B) }.

add_expr(E) --> mul_expr(L), add_loop(L, E).
add_loop(L, E) --> [sym('+')], !, mul_expr(R), add_loop(bin(add, L, R), E).
```

No Haskell, o mesmo é descida recursiva com a lista de tokens passada
explicitamente por uma mônada de estado. Aqui a lista é implícita, e as regras
se leem como a gramática que elas são.

> O resumo honesto: **Prolog não ajudou na parte que eu esperava e ajudou
> muito na parte que eu não esperava.** A inferência saiu do mesmo tamanho; o
> parser encolheu pela metade.

### Dois defeitos do caminho, que valem mais que o resultado

**`%` inicia comentário em Prolog.** A regra do operador de módulo era
`mul_loop(L, E) --> [sym(%)], !, ...` — e o `%` apagou o resto da linha. O erro
foi:

```
Syntax error: Operator expected
```

numa coluna onde não há operador nenhum, porque a linha que o parser viu
terminava ali. Todos os símbolos passaram a ser citados (`sym('%')`), inclusive
os que funcionariam — deixar alguns citados e outros não é convidar o próximo
erro.

**E a diretiva do topo mudou o significado de todas as aspas do arquivo.** O
lexer precisa de `:- set_prolog_flag(double_quotes, codes)` para casar
`sym_duplo("<=", '<=')` com `append/3`. A consequência é que `"Int"` no
impressor virou `[73,110,116]`, e 11 dos 23 casos quebraram com:

```
string_concat/3: Type error: `atomic' expected, found `[73,110,116]' (a list)
```

A mensagem fala de tipo errado numa função de concatenação, e aponta a linha do
`main/1`. **Não menciona a diretiva**, que está 60 linhas acima e é a causa. A
correção foi usar átomos (`'Int'`), que não dependem da flag.

## O contrato é mais severo do que "aceita ou recusa"

`forge types` imprime o tipo inferido de cada declaração, **incluindo os nomes
das variáveis de tipo**:

```
compose : forall t2 t3 t4. (t3 -> t4) -> (t2 -> t3) -> t2 -> t4
```

Casar isso byte a byte obriga o porte a gerar variáveis frescas na **mesma
ordem** que o Haskell, o que só acontece se ele percorrer a árvore na mesma
ordem em cada regra do algoritmo. **Um porte que inferisse os tipos corretos
com numeração diferente falha aqui.**

E os seis casos de erro exigem a mensagem idêntica, inclusive o número da
variável:

```
forge: erro de tipo: em 'bad': tipo infinito: t0 ocorre em t0 -> t1
```

É o análogo, no P02, da exigência de `.fbc` byte-idêntico nos portes do P01.

| | tem | não tem |
|---|---|---|
| **portes** | lexer, parser, Algoritmo W, `check`, `types` | codegen, montador, `emit`, `ast` |
| **referência** | tudo | — |

## Os três detalhes que decidiram o casamento

Nenhum é óbvio, e cada um teria produzido tipos *corretos* com saída
*diferente*.

**1. O contador de variáveis frescas é global ao programa.** Em Haskell,
`inferProgram` roda **um** `runInfer` para todas as declarações, então a
numeração continua de uma para a outra. Reiniciar por declaração daria
`main : forall t0. ...` onde a referência diz `t4`.

**2. `generalize` ordena lexicograficamente, não numericamente.**
`Data.Set.toList` devolve em ordem crescente de `Ord String`, então **`t10` vem
antes de `t2`**. Por sorte, `Set.Make(String).elements` do OCaml e `Set.toList`
do F# usam a mesma ordem de bytes — mas num porte para linguagem que ordenasse
numericamente, ou que usasse hash set, a saída divergiria em qualquer programa
com mais de dez variáveis de tipo.

**3. `composeSubst s1 s2` tem união enviesada à esquerda.** Em Haskell,
`M.map (applyT s1) s2 \`M.union\` s1` faz as chaves vindas de `s2` ganharem.
Em OCaml, `Map.union` exige uma função de resolução, então a escolha fica
explícita; em F#, união de mapas **não existe na biblioteca** e virou uma dobra
onde o enviesamento é código, não convenção.

## O que cada linguagem deu e cobrou

### OCaml — a tradução mais direta, e a mais verbosa

O porte é quase linha a linha: tipos algébricos, casamento de padrões
exaustivo verificado pelo compilador, `Map`/`Set` persistentes com a mesma
semântica do Haskell.

**O que cobrou:** o Haskell carrega o contador e o erro em
`StateT Int (Either String)`. OCaml não tem mônadas na biblioteca padrão nem
açúcar de `do`, então aqui o contador é **referência mutável** e o erro é
**exceção**. É menos elegante e igualmente correto — e, para um algoritmo com
estado estritamente linear como este, mais direto de ler.

Também precisou de `match (a, b) with`, com parênteses, onde F# aceita
`match a, b with`.

### F# — o mais compacto dos três, e o mais lento a partir

F# é descendente direto de OCaml rodando sobre .NET, então é a comparação mais
informativa: **mesma família de tipos, plataforma completamente outra.**

Escreveu o verificador em **496 linhas, menos que a referência em Haskell
(533)** — sintaxe leve, indentação significativa, sem `let ... in`.

**O que cobrou, e é o achado da seção:** exaustividade de casamento de padrões
é **aviso** em F# (FS0025), não erro. Sem `<TreatWarningsAsErrors>` no
`.fsproj`, um caso faltando compila e explode em execução — exatamente o que o
sistema de tipos deveria impedir. Em OCaml o mesmo descuido é erro de
compilação por padrão.

E o `.fsproj` não aceita `--` dentro de comentário XML, o que derrubou o
primeiro build com `error MSB4025`.

## A tabela comparativa

Linhas de código do **frontend apenas** (lexer, parser, AST, tipos,
inferência), sem comentários nem linhas vazias. Tempo de `forge types` num
programa pequeno, melhor de 9, **no sistema de arquivos nativo do Linux** — ver
a armadilha abaixo.

| impl | linhas | `types` | dispersão | executável |
|---|---|---|---|---|
| **Haskell** (referência) | 533 | 8 ms | 25% | 2,9 MB |
| **OCaml** | 604 | **7 ms** | 71% | **1,6 MB** |
| **F#** (ReadyToRun) | **496** | 66 ms | 183% | 84 MB |
| **F#** (framework) | — | 118 ms | 128% | — |

### O que a tabela sustenta, e o que não

**Haskell e OCaml são indistinguíveis aqui.** 8 ms contra 7 ms, com dispersão
de 25% e 71% — a diferença está muito dentro do ruído, e afirmar que um é mais
rápido seria invenção. O que se pode dizer é que os dois estão na casa de
**uma dezena de milissegundos**.

**F# é 8x a 17x mais lento a partir, e isso está estabelecido** — 66 ms contra
7–8 ms, com as faixas longe de se tocarem. A causa não é o algoritmo: é
inicialização do runtime .NET mais JIT. `ReadyToRun` corta quase metade
(118 → 66 ms) e não fecha a diferença.

**E isso importa, mas só para este uso.** Um compilador de linha de comando é
invocado uma vez por arquivo, então 60 ms de partida aparecem em cada chamada.
Num processo longo — servidor, IDE — o custo é pago uma vez e desaparece. O
número mede *este* padrão de uso, não a plataforma.

**84 MB contra 1,6 MB** é a outra face da mesma moeda: o build autocontido do
F# carrega o runtime inteiro.

## A armadilha que quase me fez publicar o contrário

A primeira medição deu **ReadyToRun mais LENTO que o framework-dependent**:
366 ms contra 246 ms. Isso contradiz o propósito do ReadyToRun, e eu quase
publiquei assim.

A causa não era o .NET: era **onde os arquivos estavam.** Este repositório fica
em `/mnt/c`, o sistema de arquivos do Windows visto pelo WSL2, que é lento para
abrir muitos arquivos pequenos. O build autocontido tem ~84 MB espalhados em
centenas de DLLs, e paga isso em cada partida.

Copiando os **mesmos binários** para `/root`, no sistema de arquivos nativo:

| | `/mnt/c` | `/root` | fator |
|---|---|---|---|
| F# ReadyToRun | 366 ms | **66 ms** | **5,5x** |
| F# framework | 246 ms | 119 ms | 2,1x |
| OCaml (controle) | 23 ms | 15 ms | 1,5x |

No sistema nativo, **ReadyToRun é mais rápido**, como se espera. A conclusão
original era artefato do local da medição — e o controle com o OCaml é o que
prova: ele também melhorou, mas só 1,5x, porque é **um** arquivo de 1,6 MB.

O confundidor aqui não foi carga de CPU, foi **sistema de arquivos**. É uma
variável que o resto do portfólio não tinha encontrado, e por isso a tabela
acima declara onde foi medida.

## O que os 23 casos cobrem, e o que não cobrem

| grupo | casos | o que exige |
|---|---|---|
| `tests/ok/` | 16 | tipos inferidos byte a byte, inclusive polimórficos e de ordem superior |
| `tests/phase2/` | 1 | `check` aceita (a limitação é do backend, não do sistema de tipos) |
| `tests/err/` | 6 | mensagem idêntica, com nome da declaração e número da variável |

**O que não cobrem:** os portes não geram código, então nada aqui verifica que
a inferência produziu tipos *úteis* para o codegen — só que produziu os
**mesmos** da referência. Se a referência estiver errada, os portes concordam
com o erro.

É a limitação estrutural de verificar por equivalência em vez de por
especificação, e é o que as provas formais do roadmap (Lean, Coq, Agda, Idris)
existem para resolver: elas verificam o algoritmo contra o **teorema**, não
contra outra implementação.
