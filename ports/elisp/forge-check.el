;;; forge-check.el --- nono porte do verificador de tipos  -*- lexical-binding: t -*-

;; Uso:
;;     emacs -Q --batch -l ports/elisp/forge-check.el -- types prog.fg
;;     ./ports/elisp/roda.sh types prog.fg
;;
;; Mesmo contrato dos outros oito portes: a saida tem de ser BYTE A BYTE
;; identica a do Haskell em `forge types` e `forge check`, sobre os 23 casos de
;; `tests/` -- inclusive a ORDEM de numeracao das variaveis de tipo frescas e o
;; texto exato das seis mensagens de erro.
;;
;; ===========================================================================
;; AS PERGUNTAS QUE SO ESTE PORTE RESPONDE
;; ===========================================================================
;;
;; Ja havia quatro Lisps (Racket, Common Lisp, dois Schemes e Clojure). Um
;; quinto so se justifica se perguntar algo que nenhum dos outros pergunta.
;;
;; ## 1. O limite de recursao e um NUMERO, e ele e baixo
;;
;; Medido nesta instalacao:
;;
;;     max-lisp-eval-depth = 1600
;;
;; Isso e diferente de tudo o mais aqui. O Clojure estoura entre 4968 e 5000
;; quadros da JVM, e o estouro e um `StackOverflowError` que ESCAPA do
;; `catch`. O Emacs tem um limite explicito, configuravel, e que sinaliza um
;; erro Lisp COMUM:
;;
;;     (condition-case e (prof 100000) (error (car e)))  =>  excessive-lisp-nesting
;;
;; Ou seja: aqui o estouro e capturavel, e portanto PROGRAMAVEL. Um porte pode
;; decidir o que fazer com ele. Nos outros o processo simplesmente morre.
;;
;; O `ports/elisp/limite.sh` mede onde isso morde de verdade.
;;
;; ## 2. `defvar` tem escopo DINAMICO mesmo com lexical-binding ligado
;;
;; Esta e a armadilha que nenhuma das outras oito linguagens tem. Medido:
;;
;;     (defvar dinamica 1)
;;     (defun le-dinamica () dinamica)
;;     (let ((dinamica 2)) (le-dinamica))   =>  2
;;
;; Leia de novo: um `let` numa funcao mudou o que OUTRA funcao leu. Em
;; qualquer um dos outros portes isso e impossivel -- um `let` local nao
;; alcanca outro escopo.
;;
;; O cookie `lexical-binding: t` no topo deste arquivo torna lexicais as
;; variaveis de `let` e os parametros (medido: um `lambda` fecha sobre elas
;; corretamente), mas NAO muda o comportamento de um `defvar`: declarar algo
;; com `defvar` e justamente pedir escopo dinamico.
;;
;; Aqui isso e usado de proposito, e nao sofrido -- ver `forge--contador`
;; abaixo.
;;
;; ## 3. Um unico espaco de nomes global, sem modulos
;;
;; Emacs Lisp nao tem namespaces. Um `(defun fresh ...)` neste arquivo
;; competiria com qualquer `fresh` de qualquer pacote carregado. A convencao e
;; prefixar tudo, e e por isso que todo nome aqui comeca com `forge--`.
;;
;; Nao e cosmetico: o porte roda com `emacs -Q`, que NAO carrega os arquivos
;; de site. Sem o `-Q`, esta instalacao carrega
;; `/etc/emacs/site-start.d/50erlang-mode.el` e companhia, e eles IMPRIMEM
;; linhas de "Loading ..." na saida -- o que quebraria a comparacao byte a
;; byte antes de qualquer questao de tipos. Isso foi medido, e e a razao do
;; `-Q` no roda.sh.

;;; Code:

;; ===========================================================================
;; ERROS
;; ===========================================================================
;;
;; `define-error` cria um sinal proprio, o que permite distinguir um erro do
;; forge de um erro do Emacs. Isso importa porque `condition-case` com `error`
;; pegaria tambem `wrong-type-argument` e `excessive-lisp-nesting` -- e um bug
;; no porte apareceria como mensagem de tipo do forge, mentindo sobre a causa.

(define-error 'forge-erro "erro do forge")

(defun forge--falha (msg)
  "Sinaliza MSG como erro do forge."
  (signal 'forge-erro (list msg)))

(defun forge--msg (err)
  "Extrai o texto de ERR, um sinal de `forge-erro'."
  (car (cdr err)))

;; ===========================================================================
;; LEXER
;; ===========================================================================

(defconst forge--simbolos-duplos '("<=" ">=" "==" "!=" "->"))
(defconst forge--simbolos-simples
  '("\\" "+" "-" "*" "/" "%" "<" ">" "=" "(" ")" ";"))
(defconst forge--palavras-chave
  '("let" "rec" "in" "if" "then" "else" "true" "false"))

;; Os predicados de caractere trabalham sobre o inteiro do caractere, nao sobre
;; um objeto -- em Emacs Lisp um caractere E um inteiro. As classes vem das
;; tabelas do proprio Emacs via `string-match-p`, para nao recriar a nocao de
;; "letra" a mao.
(defun forge--alpha-p (c)
  (or (string-match-p "[[:alpha:]]" (char-to-string c)) (eq c ?_)))

(defun forge--alnum-p (c)
  (or (string-match-p "[[:alnum:]]" (char-to-string c)) (eq c ?_) (eq c ?')))

(defun forge--digito-p (c)
  (and (>= c ?0) (<= c ?9)))

;; ## `[[:space:]]` NAO serve aqui, e isso custou o primeiro teste
;;
;; Minha primeira versao usava `(string-match-p "[[:space:]]" ...)`. O porte
;; recusou o primeiro arquivo com `caractere inesperado ` -- a mensagem
;; parecia truncada, e nao estava: o caractere era o fim de linha, que
;; imprime vazio.
;;
;; Medido, com as sequencias escritas por extenso para nao se perderem:
;;
;;     [[:space:]] contra nova-linha  => nil
;;     [[:space:]] contra retorno      => nil
;;     [[:space:]] contra espaco       => 0
;;     [[:space:]] contra tabulacao    => 0
;;
;; Em Emacs Lisp `[[:space:]]` e definido pela TABELA DE SINTAXE do buffer
;; atual, e nao pelo POSIX. Nova linha nao tem sintaxe de espaco em branco na
;; tabela padrao, entao a classe que todo outro regex do mundo trata como
;; "qualquer espaco" aqui exclui justamente o separador mais comum.
;;
;; Nenhuma das outras oito linguagens tem uma classe de caractere cujo
;; significado dependa do estado do programa. A correcao e nao perguntar a
;; tabela:
(defconst forge--brancos (list ?\s ?\t ?\n ?\r ?\f ?\v))

(defun forge--branco-p (c) (memq c forge--brancos))

(defun forge--casa-prefixo (s i n lista)
  "Primeiro elemento de LISTA que e prefixo de S em I, com N o tamanho de S."
  (let (achou)
    (dolist (cand lista)
      (let ((m (length cand)))
        (when (and (not achou) (<= (+ i m) n)
                   (string= cand (substring s i (+ i m))))
          (setq achou cand))))
    achou))

(defun forge--tokenize (s)
  "Transforma S na lista de tokens, cada um `(TIPO VALOR)'."
  (let ((n (length s)) (i 0) (acc nil))
    (while (< i n)
      (let ((c (aref s i)))
        (cond
         ;; comentario `--' ate o fim da linha
         ((and (< (1+ i) n) (eq c ?-) (eq (aref s (1+ i)) ?-))
          (while (and (< i n) (not (eq (aref s i) ?\n)))
            (setq i (1+ i))))
         ((forge--branco-p c)
          (setq i (1+ i)))
         ((forge--digito-p c)
          (let ((j i))
            (while (and (< j n) (forge--digito-p (aref s j)))
              (setq j (1+ j)))
            ;; Emacs 30 tem inteiros grandes nativos, entao `string-to-number`
            ;; nao perde precisao como perderia num Lisp com so fixnums.
            (push (list 'int (string-to-number (substring s i j))) acc)
            (setq i j)))
         ((forge--alpha-p c)
          (let ((j i))
            (while (and (< j n) (forge--alnum-p (aref s j)))
              (setq j (1+ j)))
            (let ((w (substring s i j)))
              (push (list (if (member w forge--palavras-chave) 'kw 'ident) w) acc)
              (setq i j))))
         (t
          ;; Os duplos ANTES dos simples: sem isso `<=` seria lido como `<`
          ;; seguido de `=`, e `a <= b` passaria a ser uma comparacao com uma
          ;; atribuicao -- erro de sintaxe num lugar que nao tem nada de
          ;; errado.
          (let ((achou (or (forge--casa-prefixo s i n forge--simbolos-duplos)
                           (forge--casa-prefixo s i n forge--simbolos-simples))))
            (if achou
                (progn (push (list 'sym achou) acc)
                       (setq i (+ i (length achou))))
              (forge--falha (format "caractere inesperado %c" c))))))))
    (nreverse acc)))

;; ===========================================================================
;; TOKENS
;; ===========================================================================

(defun forge--espia (ts) (if ts (car ts) (list 'eof nil)))
(defun forge--tipo-tok (tk) (car tk))
(defun forge--val-tok (tk) (car (cdr tk)))

(defun forge--sym-p (tk v)
  (and (eq (forge--tipo-tok tk) 'sym) (equal (forge--val-tok tk) v)))

(defun forge--kw-p (tk v)
  (and (eq (forge--tipo-tok tk) 'kw) (equal (forge--val-tok tk) v)))

(defun forge--exige-sym (ts v)
  (if (forge--sym-p (forge--espia ts) v) (cdr ts)
    (forge--falha (format "esperava '%s'" v))))

(defun forge--exige-kw (ts v)
  (if (forge--kw-p (forge--espia ts) v) (cdr ts)
    (forge--falha (format "esperava '%s'" v))))

(defun forge--exige-ident (ts)
  "Devolve `(NOME . RESTO)'."
  (if (eq (forge--tipo-tok (forge--espia ts)) 'ident)
      (cons (forge--val-tok (forge--espia ts)) (cdr ts))
    (forge--falha "esperava um identificador")))

;; ===========================================================================
;; PARSER -- descida recursiva
;; ===========================================================================
;;
;; Cada `parse-*` devolve `(NO . RESTO)`. Em Clojure isso era um vetor de dois
;; elementos; aqui um cons e o idioma, e `car`/`cdr` bastam.

(defun forge--enrola-lams (params corpo)
  "Transforma PARAMS em lambdas aninhados em volta de CORPO."
  (let ((c corpo))
    (dolist (p (reverse params))
      (setq c (list 'lam p c)))
    c))

(defun forge--parse-params (ts)
  (let ((acc nil))
    (while (eq (forge--tipo-tok (forge--espia ts)) 'ident)
      (push (forge--val-tok (forge--espia ts)) acc)
      (setq ts (cdr ts)))
    (cons (nreverse acc) ts)))

(defun forge--parse-decl (ts)
  (let* ((recp (forge--kw-p (forge--espia ts) "rec"))
         (ts1 (if recp (cdr ts) ts))
         (r1 (forge--exige-ident ts1))
         (nome (car r1))
         (r2 (forge--parse-params (cdr r1)))
         (params (car r2))
         (ts4 (forge--exige-sym (cdr r2) "="))
         (r3 (forge--parse-expr ts4)))
    (cons (list recp nome params (car r3)) (cdr r3))))

(defun forge--decl-rec (d) (nth 0 d))
(defun forge--decl-nome (d) (nth 1 d))
(defun forge--decl-params (d) (nth 2 d))
(defun forge--decl-corpo (d) (nth 3 d))

(defun forge--parse-programa (ts)
  (let ((acc nil))
    (while (forge--kw-p (forge--espia ts) "let")
      (let ((r (forge--parse-decl (cdr ts))))
        (push (car r) acc)
        (setq ts (cdr r))))
    (nreverse acc)))

(defconst forge--rel-ops
  '(("<" . lt) ("<=" . le) (">" . gt) (">=" . ge) ("==" . eq) ("!=" . ne)))
(defconst forge--add-ops '(("+" . add) ("-" . sub)))
(defconst forge--mul-ops '(("*" . mul) ("/" . dv) ("%" . md)))

(defun forge--op-de (tk tabela)
  (and (eq (forge--tipo-tok tk) 'sym)
       (cdr (assoc (forge--val-tok tk) tabela))))

(defun forge--parse-binaria-esquerda (ts proximo tabela)
  (let* ((r (funcall proximo ts))
         (l (car r)))
    (setq ts (cdr r))
    (let ((op (forge--op-de (forge--espia ts) tabela)))
      (while op
        (let ((r2 (funcall proximo (cdr ts))))
          (setq l (list 'bin op l (car r2)))
          (setq ts (cdr r2)))
        (setq op (forge--op-de (forge--espia ts) tabela))))
    (cons l ts)))

;; `comeca-atomo-p` e o `startsAtom` do Haskell, e existe para que `f x` seja
;; aplicacao e `f + x` nao seja.
(defun forge--comeca-atomo-p (tk)
  (or (eq (forge--tipo-tok tk) 'int)
      (eq (forge--tipo-tok tk) 'ident)
      (forge--kw-p tk "true") (forge--kw-p tk "false")
      (forge--sym-p tk "(")))

(defun forge--parse-app (ts)
  (let* ((r (forge--parse-atomo ts))
         (f (car r)))
    (setq ts (cdr r))
    (while (forge--comeca-atomo-p (forge--espia ts))
      (let ((r2 (forge--parse-atomo ts)))
        (setq f (list 'app f (car r2)))
        (setq ts (cdr r2))))
    (cons f ts)))

(defun forge--parse-unaria (ts)
  (if (forge--sym-p (forge--espia ts) "-")
      (let ((r (forge--parse-unaria (cdr ts))))
        (cons (list 'neg (car r)) (cdr r)))
    (forge--parse-app ts)))

(defun forge--parse-mul (ts)
  (forge--parse-binaria-esquerda ts #'forge--parse-unaria forge--mul-ops))

(defun forge--parse-add (ts)
  (forge--parse-binaria-esquerda ts #'forge--parse-mul forge--add-ops))

;; Comparacoes NAO associam: `a < b < c` e erro de sintaxe, e nao um
;; encadeamento silenciosamente errado como em C.
(defun forge--parse-cmp (ts)
  (let* ((r (forge--parse-add ts))
         (l (car r))
         (ts1 (cdr r))
         (op (forge--op-de (forge--espia ts1) forge--rel-ops)))
    (if op
        (let ((r2 (forge--parse-add (cdr ts1))))
          (cons (list 'bin op l (car r2)) (cdr r2)))
      (cons l ts1))))

;; `;` associa a DIREITA e tem a precedencia mais baixa.
(defun forge--parse-seq (ts)
  (let* ((r (forge--parse-cmp ts))
         (l (car r))
         (ts1 (cdr r)))
    (if (forge--sym-p (forge--espia ts1) ";")
        (let ((r2 (forge--parse-expr (cdr ts1))))
          (cons (list 'seq l (car r2)) (cdr r2)))
      (cons l ts1))))

(defun forge--parse-expr (ts)
  (let ((tk (forge--espia ts)))
    (cond
     ((forge--kw-p tk "if")
      (let* ((r1 (forge--parse-expr (cdr ts)))
             (ts2 (forge--exige-kw (cdr r1) "then"))
             (r2 (forge--parse-expr ts2))
             (ts4 (forge--exige-kw (cdr r2) "else"))
             (r3 (forge--parse-expr ts4)))
        (cons (list 'if (car r1) (car r2) (car r3)) (cdr r3))))

     ((forge--kw-p tk "let")
      (let* ((ts0 (cdr ts))
             (recp (forge--kw-p (forge--espia ts0) "rec"))
             (ts1 (if recp (cdr ts0) ts0))
             (r1 (forge--exige-ident ts1))
             (nome (car r1))
             (r2 (forge--parse-params (cdr r1)))
             (params (car r2))
             (ts4 (forge--exige-sym (cdr r2) "="))
             (r3 (forge--parse-expr ts4))
             (ts6 (forge--exige-kw (cdr r3) "in"))
             (r4 (forge--parse-expr ts6)))
        (cons (list 'let recp nome
                    (forge--enrola-lams params (car r3))
                    (car r4))
              (cdr r4))))

     ((forge--sym-p tk "\\")
      (let* ((r1 (forge--exige-ident (cdr ts)))
             (ts2 (forge--exige-sym (cdr r1) "->"))
             (r2 (forge--parse-expr ts2)))
        (cons (list 'lam (car r1) (car r2)) (cdr r2))))

     (t (forge--parse-seq ts)))))

(defun forge--parse-atomo (ts)
  (let ((tk (forge--espia ts)))
    (cond
     ((eq (forge--tipo-tok tk) 'int)
      (cons (list 'int (forge--val-tok tk)) (cdr ts)))
     ((forge--kw-p tk "true") (cons (list 'bool t) (cdr ts)))
     ((forge--kw-p tk "false") (cons (list 'bool nil) (cdr ts)))
     ((eq (forge--tipo-tok tk) 'ident)
      (cons (list 'var (forge--val-tok tk)) (cdr ts)))
     ((forge--sym-p tk "(")
      (let ((r (forge--parse-expr (cdr ts))))
        (cons (car r) (forge--exige-sym (cdr r) ")"))))
     (t (forge--falha "esperava uma expressao")))))

;; ===========================================================================
;; TIPOS, ESQUEMAS E SUBSTITUICOES
;; ===========================================================================
;;
;; tipo     ::= int | bool | (tv NOME) | (fun A B)
;; esquema  ::= (VARS TIPO)
;; subst    ::= lista de (NOME TIPO)
;; env      ::= lista de (NOME ESQUEMA)
;;
;; Substituicao e ambiente sao LISTAS DE PARES e nao tabelas de hash, com
;; busca pela PRIMEIRA ocorrencia. Isso e o que reproduz o `M.union`
;; left-biased do Haskell: prepender um par e o mesmo que uniao com
;; prioridade a esquerda. Com uma hash-table eu teria de me lembrar de nao
;; sobrescrever, e a ordem de numeracao das variaveis frescas -- que o
;; contrato exige -- dependeria disso.

(defun forge--esq (vars tipo) (list vars tipo))
(defun forge--esq-vars (sc) (nth 0 sc))
(defun forge--esq-tipo (sc) (nth 1 sc))

(defun forge--busca (pares k)
  "Primeira ocorrencia de K em PARES, ou nil."
  (let (achou (resto pares))
    (while (and (not achou) resto)
      (when (equal (car (car resto)) k)
        (setq achou (car (cdr (car resto)))))
      (setq resto (cdr resto)))
    achou))

;; CUIDADO: o parametro NAO pode se chamar `t`. Em Emacs Lisp `t` e o valor
;; verdadeiro, e um parametro com esse nome o sombrearia dentro da funcao --
;; todo `(if cond t nil)` ali dentro passaria a ler o argumento. Nenhuma das
;; outras oito linguagens tem essa colisao, e o erro seria silencioso.
(defun forge--tv-p (ty) (and (consp ty) (eq (car ty) 'tv)))
(defun forge--fun-p (ty) (and (consp ty) (eq (car ty) 'fun)))

(defun forge--apply-t (s ty)
  (cond
   ((forge--tv-p ty)
    (let ((v (forge--busca s (nth 1 ty)))) (if v v ty)))
   ((forge--fun-p ty)
    (list 'fun (forge--apply-t s (nth 1 ty)) (forge--apply-t s (nth 2 ty))))
   (t ty)))

(defun forge--apply-s (s sc)
  (forge--esq
   (forge--esq-vars sc)
   (forge--apply-t
    (seq-filter (lambda (p) (not (member (car p) (forge--esq-vars sc)))) s)
    (forge--esq-tipo sc))))

(defun forge--apply-env (s env)
  (mapcar (lambda (par)
            (list (car par) (forge--apply-s s (car (cdr par)))))
          env))

(defun forge--compose (s1 s2)
  "Composicao: S2 aplicada por S1, com S1 depois -- a primeira ocorrencia vence."
  (append (mapcar (lambda (p) (list (car p) (forge--apply-t s1 (car (cdr p))))) s2)
          s1))

(defun forge--compose* (&rest ss)
  (let ((acc nil))
    (dolist (s (reverse ss))
      (setq acc (forge--compose acc s)))
    acc))

(defun forge--ftv-bruto (ty)
  (cond
   ((forge--tv-p ty) (list (nth 1 ty)))
   ((forge--fun-p ty)
    (append (forge--ftv-bruto (nth 1 ty)) (forge--ftv-bruto (nth 2 ty))))
   (t nil)))

;; Ordenado e sem repeticao: a ORDEM e parte do contrato, porque ela decide os
;; nomes do `forall`. `sort` destroi a lista em Emacs Lisp, por isso a copia.
(defun forge--ftv (ty)
  (sort (delete-dups (copy-sequence (forge--ftv-bruto ty))) #'string<))

(defun forge--ftv-scheme (sc)
  (seq-filter (lambda (v) (not (member v (forge--esq-vars sc))))
              (forge--ftv (forge--esq-tipo sc))))

(defun forge--ftv-env (env)
  (let ((acc nil))
    (dolist (par env)
      (setq acc (append acc (forge--ftv-scheme (car (cdr par))))))
    (sort (delete-dups acc) #'string<)))

(defun forge--generalize (env ty)
  (let ((livres (forge--ftv-env env)))
    (forge--esq (seq-filter (lambda (v) (not (member v livres)))
                            (forge--ftv ty))
                ty)))

;; ===========================================================================
;; IMPRESSAO
;; ===========================================================================

(defun forge--pt (paren ty)
  (cond
   ((eq ty 'int) "Int")
   ((eq ty 'bool) "Bool")
   ((forge--tv-p ty) (nth 1 ty))
   (t (let ((interno (concat (forge--pt t (nth 1 ty)) " -> "
                             (forge--pt nil (nth 2 ty)))))
        (if paren (concat "(" interno ")") interno)))))

(defun forge--pretty-type (ty) (forge--pt nil ty))

(defun forge--pretty-scheme (sc)
  (if (null (forge--esq-vars sc))
      (forge--pretty-type (forge--esq-tipo sc))
    (concat "forall " (mapconcat #'identity (forge--esq-vars sc) " ") ". "
            (forge--pretty-type (forge--esq-tipo sc)))))

;; ===========================================================================
;; UNIFICACAO
;; ===========================================================================

;; O teste de ocorrencia e o que impede construir um tipo infinito. Sem ele,
;; `\x -> x x` unificaria `a` com `a -> b` e a inferencia entraria em laco --
;; ou devolveria um tipo ciclico que estoura a pilha so na hora de imprimir.
;; Aqui esse estouro seria `excessive-lisp-nesting`, capturavel; nos outros
;; portes seria a morte do processo.
(defun forge--liga-var (v ty)
  (cond
   ((equal ty (list 'tv v)) nil)
   ((member v (forge--ftv ty))
    (forge--falha (format "tipo infinito: %s ocorre em %s"
                          v (forge--pretty-type ty))))
   (t (list (list v ty)))))

(defun forge--unify (a b)
  (cond
   ((and (eq a 'int) (eq b 'int)) nil)
   ((and (eq a 'bool) (eq b 'bool)) nil)
   ((and (forge--fun-p a) (forge--fun-p b))
    (let* ((s1 (forge--unify (nth 1 a) (nth 1 b)))
           (s2 (forge--unify (forge--apply-t s1 (nth 2 a))
                             (forge--apply-t s1 (nth 2 b)))))
      (forge--compose s2 s1)))
   ((forge--tv-p a) (forge--liga-var (nth 1 a) b))
   ((forge--tv-p b) (forge--liga-var (nth 1 b) a))
   (t (forge--falha (format "nao consegui unificar %s com %s"
                            (forge--pretty-type a) (forge--pretty-type b))))))

;; ===========================================================================
;; VARIAVEIS FRESCAS -- e o escopo dinamico usado de proposito
;; ===========================================================================
;;
;; Este `defvar` e a demonstracao da pergunta 2 do cabecalho, e nao um
;; descuido.
;;
;; Em Clojure o contador e um `atom` e o reinicio e `(reset! contador 0)`: uma
;; MUTACAO, que vale para todo mundo e para sempre. Aqui, por `forge--contador`
;; ter escopo dinamico, o reinicio pode ser um `let`:
;;
;;     (let ((forge--contador 0)) (forge--infer-programa decls))
;;
;; e o valor antigo volta sozinho ao sair. Nada foi mutado.
;;
;; Isso e genuinamente melhor aqui -- e e a mesma propriedade que, num
;; programa grande, faz um `let` de uma funcao mudar silenciosamente o que
;; outra le. A conveniencia e o risco sao o MESMO mecanismo, e esse e o
;; conteudo deste porte.

(defvar forge--contador 0
  "Proximo numero de variavel de tipo fresca.")

(defun forge--fresh ()
  (let ((n forge--contador))
    (setq forge--contador (1+ n))
    (list 'tv (format "t%d" n))))

(defun forge--instantiate (sc)
  ;; `mapcar` avalia da esquerda para a direita, e a ORDEM das chamadas a
  ;; `forge--fresh` e parte do contrato: um porte que instanciasse na ordem
  ;; inversa inferiria os mesmos tipos com nomes trocados, e falharia nos 23
  ;; casos.
  (forge--apply-t
   (mapcar (lambda (v) (list v (forge--fresh))) (forge--esq-vars sc))
   (forge--esq-tipo sc)))

(defconst forge--builtins
  (list (list "print" (forge--esq nil (list 'fun 'int 'int)))
        (list "gc" (forge--esq nil (list 'fun 'int 'int)))))

;; ===========================================================================
;; INFERENCIA -- Algoritmo W
;; ===========================================================================
;;
;; Devolve `(SUBST TIPO)`.

(defun forge--infer (env e)
  (let ((tag (car e)))
    (cond
     ((eq tag 'int) (list nil 'int))
     ((eq tag 'bool) (list nil 'bool))

     ((eq tag 'var)
      (let ((sc (forge--busca env (nth 1 e))))
        (unless sc
          (forge--falha (format "variavel nao definida: %s" (nth 1 e))))
        (list nil (forge--instantiate sc))))

     ((eq tag 'lam)
      (let* ((tv (forge--fresh))
             (r (forge--infer (cons (list (nth 1 e) (forge--esq nil tv)) env)
                              (nth 2 e)))
             (s1 (nth 0 r)))
        (list s1 (list 'fun (forge--apply-t s1 tv) (nth 1 r)))))

     ((eq tag 'app)
      (let* ((r1 (forge--infer env (nth 1 e)))
             (s1 (nth 0 r1))
             (r2 (forge--infer (forge--apply-env s1 env) (nth 2 e)))
             (s2 (nth 0 r2))
             (tv (forge--fresh))
             (s3 (forge--unify (forge--apply-t s2 (nth 1 r1))
                               (list 'fun (nth 1 r2) tv))))
        (list (forge--compose* s3 s2 s1) (forge--apply-t s3 tv))))

     ((eq tag 'neg)
      (let* ((r1 (forge--infer env (nth 1 e)))
             (s2 (forge--unify (nth 1 r1) 'int)))
        (list (forge--compose s2 (nth 0 r1)) 'int)))

     ((eq tag 'bin)
      (let* ((op (nth 1 e))
             (r1 (forge--infer env (nth 2 e)))
             (s1 (nth 0 r1))
             (r2 (forge--infer (forge--apply-env s1 env) (nth 3 e)))
             (s2 (nth 0 r2))
             (t1p (forge--apply-t s2 (nth 1 r1)))
             (t2 (nth 1 r2)))
        (cond
         ((memq op '(add sub mul dv md))
          (let* ((sa (forge--unify t1p 'int))
                 (sb (forge--unify (forge--apply-t sa t2) 'int)))
            (list (forge--compose* sb sa s2 s1) 'int)))
         ((memq op '(lt le gt ge))
          (let* ((sa (forge--unify t1p 'int))
                 (sb (forge--unify (forge--apply-t sa t2) 'int)))
            (list (forge--compose* sb sa s2 s1) 'bool)))
         (t
          ;; `==` e `!=` comparam QUALQUER tipo, desde que os dois lados
          ;; concordem -- e e por isso que o resultado e Bool e nao Int.
          (let ((sa (forge--unify t1p (forge--apply-t s2 t2))))
            (list (forge--compose* sa s2 s1) 'bool))))))

     ((eq tag 'if)
      (let* ((r1 (forge--infer env (nth 1 e)))
             (s2 (forge--unify (nth 1 r1) 'bool))
             (s12 (forge--compose s2 (nth 0 r1)))
             (env1 (forge--apply-env s12 env))
             (r3 (forge--infer env1 (nth 2 e)))
             (s3 (nth 0 r3))
             (r4 (forge--infer (forge--apply-env s3 env1) (nth 3 e)))
             (s4 (nth 0 r4))
             (s5 (forge--unify (forge--apply-t s4 (nth 1 r3)) (nth 1 r4))))
        (list (forge--compose* s5 s4 s3 s12) (forge--apply-t s5 (nth 1 r4)))))

     ((eq tag 'seq)
      (let* ((r1 (forge--infer env (nth 1 e)))
             (s1 (nth 0 r1))
             (r2 (forge--infer (forge--apply-env s1 env) (nth 2 e))))
        (list (forge--compose (nth 0 r2) s1) (nth 1 r2))))

     ((eq tag 'let)
      ;; (let RECP NOME RHS CORPO)
      (let ((recp (nth 1 e)) (nome (nth 2 e)) (rhs (nth 3 e)) (corpo (nth 4 e)))
        (if recp
            (let* ((tv (forge--fresh))
                   (r1 (forge--infer
                        (cons (list nome (forge--esq nil tv)) env) rhs))
                   (s1 (nth 0 r1))
                   (s2 (forge--unify (forge--apply-t s1 tv) (nth 1 r1)))
                   (s (forge--compose s2 s1))
                   (env1 (forge--apply-env s env))
                   (sc (forge--generalize env1 (forge--apply-t s (nth 1 r1))))
                   (r3 (forge--infer (cons (list nome sc) env1) corpo)))
              (list (forge--compose (nth 0 r3) s) (nth 1 r3)))
          (let* ((r1 (forge--infer env rhs))
                 (s1 (nth 0 r1))
                 (env1 (forge--apply-env s1 env))
                 (sc (forge--generalize env1 (nth 1 r1)))
                 (r2 (forge--infer (cons (list nome sc) env1) corpo)))
            (list (forge--compose (nth 0 r2) s1) (nth 1 r2))))))

     (t (forge--falha (format "no desconhecido na AST: %s" tag))))))

(defun forge--infer-decl (env d)
  (let ((corpo (forge--enrola-lams (forge--decl-params d) (forge--decl-corpo d))))
    (if (forge--decl-rec d)
        (let* ((tv (forge--fresh))
               (r1 (forge--infer
                    (cons (list (forge--decl-nome d) (forge--esq nil tv)) env)
                    corpo))
               (s1 (nth 0 r1))
               (s2 (forge--unify (forge--apply-t s1 tv) (nth 1 r1)))
               (s (forge--compose s2 s1)))
          (forge--generalize (forge--apply-env s env)
                             (forge--apply-t s (nth 1 r1))))
      (let ((r1 (forge--infer env corpo)))
        (forge--generalize (forge--apply-env (nth 0 r1) env) (nth 1 r1))))))

(defun forge--infer-programa (decls)
  ;; O reinicio do contador e um `let` e nao uma mutacao -- ver o comentario
  ;; de `forge--contador`.
  (let ((forge--contador 0)
        (env forge--builtins)
        (acc nil))
    (dolist (d decls)
      (let ((sc (condition-case err
                    (forge--infer-decl env d)
                  (forge-erro
                   (forge--falha (format "em '%s': %s"
                                         (forge--decl-nome d)
                                         (forge--msg err)))))))
        (setq env (cons (list (forge--decl-nome d) sc) env))
        (push (list (forge--decl-nome d) sc) acc)))
    (nreverse acc)))

;; ===========================================================================
;; PONTO DE ENTRADA
;; ===========================================================================
;;
;; `frontend` e o caminho comum de `check` e `types`: as duas leem, lexam,
;; parseiam, exigem `main` e inferem, e so divergem no que IMPRIMEM.
;;
;; Ter um so lugar para isso importa mais que de costume: o
;; `ports/verifica.sh` compara `types` nos casos de sucesso e `check` nos de
;; erro. Com a checagem de `main` so no caminho de `types`, o caso
;; `sem_main.fg` passaria sem verificar nada -- foi exatamente o defeito que o
;; porte em Prolog teve.

(defun forge--le-arquivo (caminho)
  (if (not (file-readable-p caminho))
      (forge--falha (format "%s: nao consegui ler o arquivo" caminho))
    (with-temp-buffer
      ;; `insert-file-contents-literally` para que o Emacs NAO converta fim de
      ;; linha nem decodifique: o lexer trabalha sobre os bytes como estao, e
      ;; um `\r` convertido em silencio mudaria a coluna de um erro.
      (insert-file-contents-literally caminho)
      (buffer-string))))

(defun forge--frontend (caminho)
  (let* ((src (forge--le-arquivo caminho))
         (decls (forge--parse-programa (forge--tokenize src))))
    (unless (seq-find (lambda (d) (equal (forge--decl-nome d) "main")) decls)
      (forge--falha
       (format "%s: o programa precisa de uma declaracao 'main'" caminho)))
    (list decls
          (condition-case err
              (forge--infer-programa decls)
            (forge-erro
             (forge--falha (format "erro de tipo: %s" (forge--msg err))))))))

(defun forge--main (args)
  (condition-case err
      (let ((cmd (car args)) (arq (car (cdr args))))
        (cond
         ((equal cmd "version")
          (princ "forge-elisp (porte do verificador)\n"))
         ((equal cmd "types")
          (dolist (par (nth 1 (forge--frontend arq)))
            (princ (format "%s : %s\n" (car par)
                           (forge--pretty-scheme (car (cdr par)))))))
         ((equal cmd "check")
          (princ (format "ok: %d declaracoes, tipos conferem\n"
                         (length (car (forge--frontend arq))))))
         (t
          ;; Em modo batch o `message` escreve em stderr, que e onde o uso
          ;; tem de aparecer para nao poluir a comparacao de stdout.
          (message "uso: forge-check.el {check|types|version} <prog.fg>")
          (kill-emacs 64))))
    (forge-erro
     (message "forge: %s" (forge--msg err))
     (kill-emacs 1))))

;; O `argv` inclui o separador `--`, medido: ("--" "types" "prog.fg"). Sem
;; descarta-lo, o comando seria sempre "--" e o porte cairia no uso.
(forge--main (if (equal (car argv) "--") (cdr argv) argv))

;;; forge-check.el ends here
