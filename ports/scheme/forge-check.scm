;; forge-check.scm — o verificador de tipos da forge em Scheme R7RS.
;;
;;     guile --r7rs --no-auto-compile -s forge-check.scm types prog.fg
;;
;; ## O que este porte mede, e por que não é "o Racket de novo"
;;
;; Racket descende de Scheme, e a tentação é tratar este porte como uma
;; tradução de nomes. Ele não é, e as três diferenças abaixo mudam o CÓDIGO,
;; não a grafia.
;;
;; ### 1. Não há `match`
;;
;; `racket/match` é uma biblioteca do Racket, não de Scheme. O porte em Racket
;; despacha sobre a forma do valor com padrões; aqui o despacho é `cond` sobre
;; predicados, exatamente como no porte em Common Lisp.
;;
;; O projeto já mediu quanto isso custa uma vez: **18 linhas, 4,5%**, entre
;; Racket e Common Lisp. Esta é a segunda medição do mesmo custo, numa
;; linguagem que não é nenhuma das duas — e o número está no README.
;;
;; ### 2. Os registros custam quatro linhas cada, não uma
;;
;; Racket:
;;
;;     (struct tv (nome) #:transparent)
;;
;; R7RS:
;;
;;     (define-record-type <tv>
;;       (tv nome)
;;       tv?
;;       (nome tv-nome))
;;
;; São treze registros. A diferença é aritmética e está no README, mas o ponto
;; não é o volume: é que o R7RS **obriga a nomear** o construtor, o predicado
;; e cada acessor. Racket os deriva do nome do tipo.
;;
;; Isso tem um efeito que a contagem de linhas esconde: no porte em Racket, as
;; structs `var` e `app` colidiram com formas de padrão do `match` e o
;; sombreamento virou um curinga silencioso. **Aqui essa colisão não pode
;; acontecer**, porque cada nome é escrito à mão e uma colisão seria uma
;; redefinição visível.
;;
;; ### 3. O erro viaja numa continuação de escape, não numa exceção
;;
;; Esta é a diferença de desenho, e foi deliberada.
;;
;; R7RS tem `guard` e `raise`, que dariam o mesmo que o `with-handlers` do
;; Racket. Este porte usa `call-with-current-continuation` porque:
;;
;;   * é o mecanismo que Scheme tem desde 1975, e não depende de biblioteca
;;     nenhuma nem de modo de compatibilidade;
;;   * o Guile emite `WARNING: imported module (scheme base) overrides core
;;     binding 'raise'` no **stderr** quando o programa usa `raise` ou `error`
;;     vindos de `(scheme base)` — e este projeto compara stderr byte a byte
;;     nos casos de erro. O aviso quebraria a comparação por um motivo que
;;     nada tem a ver com tipos.
;;
;; A segunda razão é prática e some num dia. A primeira não: a continuação de
;; escape é o jeito Scheme, e exibi-la é parte do que o porte mostra.
;;
;; ## As funções de lista que este arquivo define, e por quê
;;
;; `filter`, `sort`, `remove-duplicates` e `string-join` **não estão no R7RS
;; small**. Guile e Chez têm todas as quatro, com assinaturas DIFERENTES:
;;
;;     Guile:  (sort lista <)
;;     Chez:   (sort < lista)
;;
;; Usar a da implementação faria o arquivo rodar num Scheme e falhar no outro,
;; com um erro de aridade a centenas de linhas da causa. As quatro estão
;; escritas aqui embaixo.
;;
;; ### E o que isso NÃO resolveu — medido, não suposto
;;
;; A intenção era que o arquivo rodasse em dois Schemes independentes, como o
;; mesmo Verilog roda em Icarus e Verilator no `p09-silicon`. **Não roda**, e
;; a causa não é nenhuma destas quatro funções:
;;
;;     $ chezscheme --program forge-check.scm types tests/ok/arit.fg
;;     Exception: library (scheme base) not found
;;
;; O Chez Scheme 10 não traz as bibliotecas do R7RS. Ele implementa R6RS
;; (`(import (rnrs))`), e `(scheme base)` precisaria de uma camada de
;; compatibilidade instalada por fora.
;;
;; Então a portabilidade do R7RS, na prática, **para antes de chegar ao
;; código**: não é o programa que usa algo fora do padrão — é a implementação
;; que não oferece o padrão. As dez funções escritas à mão continuam valendo
;; (elas removem a dependência de ASSINATURA, que é real), mas elas não são o
;; que impede o arquivo de rodar no Chez.
;;
;; O porte roda em Guile, e é isso que o README afirma. Nada além.
;;
;; ## Representação
;;
;;     tipo     ::= 'int | 'bool | (tv nome) | (fun a b)
;;     esquema  ::= (scheme-t (lista de nomes) tipo)
;;     subst    ::= lista associativa de (nome . tipo), busca na PRIMEIRA
;;     ambiente ::= lista associativa de (nome . esquema)
;;
;; Listas associativas e não tabelas de dispersão, pelo mesmo motivo do porte
;; em Racket: o `composeSubst` do Haskell é um `M.union` *left-biased*, e a
;; busca pela primeira ocorrência num `append` dá exatamente isso.

;; `exit` chega RENOMEADO para `sair`, e isso e sintaxe R7RS padrao -- nao
;; truque de Guile.
;;
;; O motivo e o mesmo do uso de continuacao em vez de `raise`: o Guile emite
;;
;;     WARNING: imported module (scheme process-context)
;;              overrides core binding `exit'
;;
;; no STDERR quando o programa usa o `exit` de `(scheme process-context)`, e
;; este projeto compara stderr byte a byte nos casos de erro. Com `rename`, o
;; nome `exit` nunca e ligado, nao ha sombreamento, e nao ha aviso.
;;
;; O mesmo cuidado explica `esta?` e `busca` escritos a mao mais abaixo, em
;; lugar de `member` e `assoc`: os dois tambem sombreiam o nucleo do Guile, e
;; o aviso sai no stderr do mesmo jeito.
(import (scheme base)
        (scheme write)
        (scheme file)
        ;; `(scheme char)` e OBRIGATORIO e eu o havia esquecido.
        ;;
        ;; `char-whitespace?`, `char-alphabetic?` e `char-numeric?` estao
        ;; nesta biblioteca, NAO em `(scheme base)`. O Guile rodou o arquivo
        ;; sem ela -- ele oferece os predicados de qualquer forma -- e o MIT
        ;; Scheme recusou:
        ;;
        ;;     ;Unbound variable: char-whitespace?
        ;;
        ;; O import estava errado pelo PADRAO, e so a segunda implementacao
        ;; disse. Uma implementacao permissiva nao e mais conveniente: ela
        ;; esconde o defeito ate o dia em que alguem roda o arquivo em outro
        ;; lugar.
        (scheme char)
        (rename (scheme process-context) (exit sair)))

;; ===========================================================================
;; O QUE O R7RS SMALL NÃO TEM
;; ===========================================================================
;;
;; Ver o cabeçalho: as quatro existem em Guile e Chez com assinaturas
;; incompatíveis, e escrevê-las aqui é o que torna o arquivo independente de
;; qual Scheme o executa.

(define (filtra pred lista)
  (cond ((null? lista) '())
        ((pred (car lista)) (cons (car lista) (filtra pred (cdr lista))))
        (else (filtra pred (cdr lista)))))

;; `member` do R7RS serviria, mas ele é um dos nomes que o Guile avisa estarem
;; sombreando o núcleo. Quatro linhas evitam o aviso e o arquivo fica legível.
(define (esta? x lista)
  (cond ((null? lista) #f)
        ((equal? x (car lista)) #t)
        (else (esta? x (cdr lista)))))

;; `assoc` idem. Devolve o PAR, como `assoc`, e #f quando não acha.
(define (busca chave alist)
  (cond ((null? alist) #f)
        ((equal? chave (car (car alist))) (car alist))
        (else (busca chave (cdr alist)))))

;; Ordenação por intercalação. Estável, e a estabilidade importa: a ordem das
;; variáveis de tipo decide o `forall t2 t3 t4` que o teste compara byte a
;; byte.
(define (ordena menor? lista)
  (define (intercala a b)
    (cond ((null? a) b)
          ((null? b) a)
          ((menor? (car b) (car a)) (cons (car b) (intercala a (cdr b))))
          (else (cons (car a) (intercala (cdr a) b)))))
  (define (primeiros lista n)
    (if (= n 0) '() (cons (car lista) (primeiros (cdr lista) (- n 1)))))
  (define (resto lista n)
    (if (= n 0) lista (resto (cdr lista) (- n 1))))
  (let ((n (length lista)))
    (if (< n 2)
        lista
        (let ((m (quotient n 2)))
          (intercala (ordena menor? (primeiros lista m))
                     (ordena menor? (resto lista m)))))))

;; Mantém a PRIMEIRA ocorrência de cada elemento, não a última. Como o
;; resultado é ordenado logo depois, a escolha não muda a saída — mas ela
;; muda se alguém usar esta função em outro lugar, e por isso está dita.
(define (sem-repeticao lista)
  (cond ((null? lista) '())
        ((esta? (car lista) (cdr lista))
         (cons (car lista) (sem-repeticao (filtra (lambda (x)
                                                    (not (equal? x (car lista))))
                                                  (cdr lista)))))
        (else (cons (car lista) (sem-repeticao (cdr lista))))))

(define (junta lista sep)
  (cond ((null? lista) "")
        ((null? (cdr lista)) (car lista))
        (else (string-append (car lista) sep (junta (cdr lista) sep)))))

(define (concatena listas)
  (if (null? listas) '() (append (car listas) (concatena (cdr listas)))))

(define (mapeia f lista)
  (if (null? lista) '() (cons (f (car lista)) (mapeia f (cdr lista)))))

(define (para-cada f lista)
  (if (null? lista) #t (begin (f (car lista)) (para-cada f (cdr lista)))))

(define (dobra-direita f inicial lista)
  (if (null? lista)
      inicial
      (f (car lista) (dobra-direita f inicial (cdr lista)))))

(define (acha pred lista)
  (cond ((null? lista) #f)
        ((pred (car lista)) (car lista))
        (else (acha pred (cdr lista)))))

;; ===========================================================================
;; REGISTROS
;; ===========================================================================
;;
;; Treze deles, quatro linhas cada. Ver o cabeçalho sobre o que isso custa e o
;; que compra.
;;
;; O nome `scheme-t` e não `scheme`: `scheme` é o prefixo de todas as
;; bibliotecas do R7RS (`(scheme base)`, `(scheme write)`), e um registro com
;; esse nome seria legal mas ilegível. O porte em Racket pôde chamá-lo
;; `scheme` porque lá a palavra não significa nada.

(define-record-type <tv>
  (tv nome)
  tv?
  (nome tv-nome))

(define-record-type <fun>
  (fun de para)
  fun?
  (de fun-de)
  (para fun-para))

(define-record-type <scheme-t>
  (scheme-t vars tipo)
  scheme-t?
  (vars scheme-t-vars)
  (tipo scheme-t-tipo))

;; AST
(define-record-type <lit-int>
  (lit-int v)
  lit-int?
  (v lit-int-v))

(define-record-type <lit-bool>
  (lit-bool v)
  lit-bool?
  (v lit-bool-v))

(define-record-type <e-var>
  (e-var nome)
  e-var?
  (nome e-var-nome))

(define-record-type <lam>
  (lam param corpo)
  lam?
  (param lam-param)
  (corpo lam-corpo))

(define-record-type <e-app>
  (e-app f a)
  e-app?
  (f e-app-f)
  (a e-app-a))

(define-record-type <neg>
  (neg e)
  neg?
  (e neg-e))

(define-record-type <bin>
  (bin op a b)
  bin?
  (op bin-op)
  (a bin-a)
  (b bin-b))

(define-record-type <if-e>
  (if-e c a b)
  if-e?
  (c if-e-c)
  (a if-e-a)
  (b if-e-b))

(define-record-type <seq>
  (seq a b)
  seq?
  (a seq-a)
  (b seq-b))

(define-record-type <let-e>
  (let-e rec? nome rhs corpo)
  let-e?
  (rec? let-e-rec?)
  (nome let-e-nome)
  (rhs let-e-rhs)
  (corpo let-e-corpo))

(define-record-type <decl>
  (decl rec? nome params corpo)
  decl?
  (rec? decl-rec?)
  (nome decl-nome)
  (params decl-params)
  (corpo decl-corpo))

;; ===========================================================================
;; ERRO — por continuação de escape
;; ===========================================================================
;;
;; `*escapa*` guarda a continuação instalada mais recentemente. `falha` a
;; invoca com a mensagem, e o controle volta direto para quem instalou, sem
;; desenrolar nada à mão.
;;
;; É mutação de uma variável global, e isso é deliberado: as duas camadas de
;; contexto (a inferência acrescenta "em 'nome':", o topo acrescenta "forge: ")
;; precisam ANINHAR, e salvar/restaurar em volta de cada instalação dá o
;; aninhamento sem passar um parâmetro por toda a inferência.

(define *escapa* #f)

(define (falha msg)
  (if *escapa*
      (*escapa* msg)
      ;; Sem ninguém instalado, falhar aqui é melhor que seguir com um valor
      ;; inventado. Não deve acontecer: `principal` instala antes de tudo.
      (begin (display "forge: ") (display msg) (newline) (sair 1))))

;; Roda `corpo-proc`; se ele falhar, chama `trata` com a mensagem.
;; A continuação anterior é restaurada nos DOIS caminhos.
(define (tentando corpo-proc trata)
  (let ((anterior *escapa*))
    (let ((r (call-with-current-continuation
              (lambda (k)
                (set! *escapa* (lambda (msg) (k (cons 'erro msg))))
                (cons 'ok (corpo-proc))))))
      (set! *escapa* anterior)
      (if (eq? (car r) 'erro)
          (trata (cdr r))
          (cdr r)))))

(define (num->txt n) (number->string n))

;; ===========================================================================
;; LÉXICO
;; ===========================================================================
;;
;; Tokens: (int n) | (ident s) | (kw s) | (sym s)
;;
;; A ordem dos símbolos de dois caracteres ANTES dos de um é significativa: se
;; `<` fosse testado antes de `<=`, a entrada `<=` lexaria como `<` seguido de
;; `=` e o erro apareceria no parser, longe da causa.

(define simbolos-duplos '("<=" ">=" "==" "!=" "->"))
(define simbolos-simples '("\\" "+" "-" "*" "/" "%" "<" ">" "=" "(" ")" ";"))
(define palavras-chave '("let" "rec" "in" "if" "then" "else" "true" "false"))

(define (alpha? c) (or (char-alphabetic? c) (char=? c #\_)))
(define (alnum? c) (or (char-alphabetic? c) (char-numeric? c)
                       (char=? c #\_) (char=? c #\')))

(define (casa-simbolo s i n lista)
  (cond ((null? lista) #f)
        ((and (<= (+ i (string-length (car lista))) n)
              (string=? (car lista)
                        (substring s i (+ i (string-length (car lista))))))
         (car lista))
        (else (casa-simbolo s i n (cdr lista)))))

(define (tokenize s)
  (define n (string-length s))
  (let laco ((i 0) (acc '()))
    (cond
     ((>= i n) (reverse acc))

     ;; Comentário de linha, ANTES do símbolo `-`: um `--` lido como dois
     ;; menos faria `-- comentario` virar expressão, e o erro falaria de
     ;; sintaxe numa linha que é prosa.
     ((and (< (+ i 1) n)
           (char=? (string-ref s i) #\-)
           (char=? (string-ref s (+ i 1)) #\-))
      (let pula ((j i))
        (cond ((>= j n) (laco j acc))
              ((char=? (string-ref s j) #\newline) (laco j acc))
              (else (pula (+ j 1))))))

     ((char-whitespace? (string-ref s i)) (laco (+ i 1) acc))

     ((char-numeric? (string-ref s i))
      (let digitos ((j i))
        (if (and (< j n) (char-numeric? (string-ref s j)))
            (digitos (+ j 1))
            (laco j (cons (list 'int (string->number (substring s i j)))
                          acc)))))

     ((alpha? (string-ref s i))
      (let palavra ((j i))
        (if (and (< j n) (alnum? (string-ref s j)))
            (palavra (+ j 1))
            (let ((w (substring s i j)))
              (laco j (cons (if (esta? w palavras-chave)
                                (list 'kw w)
                                (list 'ident w))
                            acc))))))

     (else
      (let ((achou (let ((d (casa-simbolo s i n simbolos-duplos)))
                     (if d d (casa-simbolo s i n simbolos-simples)))))
        (if achou
            (laco (+ i (string-length achou)) (cons (list 'sym achou) acc))
            (falha (string-append "caractere inesperado "
                                  (string (string-ref s i))))))))))

;; ===========================================================================
;; SINTAXE — descida recursiva sobre a lista de tokens
;; ===========================================================================
;;
;; Cada função devolve dois valores: a árvore e os tokens restantes. É o que o
;; `Parser.hs` faz com uma mônada de estado, escrito à mão.

(define (tok-tipo t) (if (pair? t) (car t) #f))
(define (tok-val t) (if (pair? t) (car (cdr t)) #f))

(define (espia ts) (if (null? ts) '(eof) (car ts)))

(define (e-sym? t v) (and (eq? (tok-tipo t) 'sym) (string=? (tok-val t) v)))
(define (e-kw? t v) (and (eq? (tok-tipo t) 'kw) (string=? (tok-val t) v)))

(define (exige-sym ts v)
  (if (e-sym? (espia ts) v)
      (cdr ts)
      (falha (string-append "esperava '" v "'"))))

(define (exige-kw ts v)
  (if (e-kw? (espia ts) v)
      (cdr ts)
      (falha (string-append "esperava '" v "'"))))

(define (exige-ident ts)
  (if (eq? (tok-tipo (espia ts)) 'ident)
      (values (tok-val (espia ts)) (cdr ts))
      (falha "esperava um identificador")))

;; Nenhum separador entre declarações de topo: uma expressão só pode ser
;; ESTENDIDA por operador infixo ou por aplicação, e `let` não inicia um
;; átomo. Então encontrar `let` ao fim de um corpo só pode ser declaração
;; nova.
(define (parse-programa ts)
  (let laco ((ts ts) (acc '()))
    (if (e-kw? (espia ts) "let")
        (let-values (((d ts2) (parse-decl (cdr ts))))
          (laco ts2 (cons d acc)))
        (reverse acc))))

(define (parse-decl ts)
  (let* ((rec? (e-kw? (espia ts) "rec"))
         (ts1 (if rec? (cdr ts) ts)))
    (let-values (((nome ts2) (exige-ident ts1)))
      (let-values (((params ts3) (parse-params ts2)))
        (let ((ts4 (exige-sym ts3 "=")))
          (let-values (((corpo ts5) (parse-expr ts4)))
            (values (decl rec? nome params corpo) ts5)))))))

(define (parse-params ts)
  (let laco ((ts ts) (acc '()))
    (if (eq? (tok-tipo (espia ts)) 'ident)
        (laco (cdr ts) (cons (tok-val (espia ts)) acc))
        (values (reverse acc) ts))))

(define (enrola-lams params corpo)
  (dobra-direita (lambda (p c) (lam p c)) corpo params))

(define (parse-expr ts)
  (let ((t (espia ts)))
    (cond
     ((e-kw? t "if")
      (let-values (((c ts1) (parse-expr (cdr ts))))
        (let ((ts2 (exige-kw ts1 "then")))
          (let-values (((a ts3) (parse-expr ts2)))
            (let ((ts4 (exige-kw ts3 "else")))
              (let-values (((b ts5) (parse-expr ts4)))
                (values (if-e c a b) ts5)))))))

     ((e-kw? t "let")
      (let* ((ts0 (cdr ts))
             (rec? (e-kw? (espia ts0) "rec"))
             (ts1 (if rec? (cdr ts0) ts0)))
        (let-values (((nome ts2) (exige-ident ts1)))
          (let-values (((params ts3) (parse-params ts2)))
            (let ((ts4 (exige-sym ts3 "=")))
              (let-values (((rhs ts5) (parse-expr ts4)))
                (let ((ts6 (exige-kw ts5 "in")))
                  (let-values (((corpo ts7) (parse-expr ts6)))
                    ;; Os parâmetros são currificados AQUI, ao contrário das
                    ;; declarações de topo: um `let` local nunca é alvo de
                    ;; `CALL` direto, então a aridade não precisa ser
                    ;; preservada.
                    (values (let-e rec? nome (enrola-lams params rhs) corpo)
                            ts7)))))))))

     ((e-sym? t "\\")
      (let-values (((x ts1) (exige-ident (cdr ts))))
        (let ((ts2 (exige-sym ts1 "->")))
          (let-values (((corpo ts3) (parse-expr ts2)))
            (values (lam x corpo) ts3)))))

     (else (parse-seq ts)))))

;; `;` associa à DIREITA e tem a precedência mais baixa.
(define (parse-seq ts)
  (let-values (((l ts1) (parse-cmp ts)))
    (if (e-sym? (espia ts1) ";")
        (let-values (((r ts2) (parse-expr (cdr ts1))))
          (values (seq l r) ts2))
        (values l ts1))))

(define rel-ops '(("<" . lt) ("<=" . le) (">" . gt)
                  (">=" . ge) ("==" . eq) ("!=" . ne)))

;; Comparações NÃO associam: `a < b < c` é erro de sintaxe, e não um
;; encadeamento silenciosamente errado como em C.
(define (parse-cmp ts)
  (let-values (((l ts1) (parse-add ts)))
    (let* ((t (espia ts1))
           (par (and (eq? (tok-tipo t) 'sym) (busca (tok-val t) rel-ops))))
      (if par
          (let-values (((r ts2) (parse-add (cdr ts1))))
            (values (bin (cdr par) l r) ts2))
          (values l ts1)))))

(define (parse-binaria-esquerda ts proximo tabela)
  (let-values (((l ts1) (proximo ts)))
    (let laco ((l l) (ts ts1))
      (let* ((t (espia ts))
             (par (and (eq? (tok-tipo t) 'sym) (busca (tok-val t) tabela))))
        (if par
            (let-values (((r ts2) (proximo (cdr ts))))
              (laco (bin (cdr par) l r) ts2))
            (values l ts))))))

(define (parse-add ts)
  (parse-binaria-esquerda ts parse-mul '(("+" . add) ("-" . sub))))

(define (parse-mul ts)
  (parse-binaria-esquerda ts parse-unaria '(("*" . mul) ("/" . dv) ("%" . md))))

(define (parse-unaria ts)
  (if (e-sym? (espia ts) "-")
      (let-values (((e ts1) (parse-unaria (cdr ts))))
        (values (neg e) ts1))
      (parse-app ts)))

;; `comeca-atomo?` é o `startsAtom` do Haskell, e existe para que `f x` seja
;; aplicação e `f + x` não seja.
(define (comeca-atomo? t)
  (or (eq? (tok-tipo t) 'int)
      (eq? (tok-tipo t) 'ident)
      (e-kw? t "true")
      (e-kw? t "false")
      (e-sym? t "(")))

;; Aplicação: justaposição de átomos, associando à ESQUERDA.
(define (parse-app ts)
  (let-values (((f ts1) (parse-atomo ts)))
    (let laco ((f f) (ts ts1))
      (if (comeca-atomo? (espia ts))
          (let-values (((a ts2) (parse-atomo ts)))
            (laco (e-app f a) ts2))
          (values f ts)))))

(define (parse-atomo ts)
  (let ((t (espia ts)))
    (cond
     ((eq? (tok-tipo t) 'int) (values (lit-int (tok-val t)) (cdr ts)))
     ((e-kw? t "true") (values (lit-bool #t) (cdr ts)))
     ((e-kw? t "false") (values (lit-bool #f) (cdr ts)))
     ((eq? (tok-tipo t) 'ident) (values (e-var (tok-val t)) (cdr ts)))
     ((e-sym? t "(")
      (let-values (((e ts1) (parse-expr (cdr ts))))
        (values e (exige-sym ts1 ")"))))
     (else (falha "esperava uma expressao")))))

;; ===========================================================================
;; TIPOS, SUBSTITUIÇÕES E UNIFICAÇÃO — espelho de Types.hs
;; ===========================================================================
;;
;; Daqui para baixo, cada `cond` sobre predicados é um `match` do porte em
;; Racket. A diferença é sistemática e é o que o README mede.

(define (apply-t s t)
  (cond ((tv? t) (let ((par (busca (tv-nome t) s))) (if par (cdr par) t)))
        ((fun? t) (fun (apply-t s (fun-de t)) (apply-t s (fun-para t))))
        (else t)))

;; As variáveis quantificadas são REMOVIDAS da substituição antes de aplicar:
;; elas estão ligadas pelo próprio esquema, e substituí-las seria captura de
;; variável. É o `foldr M.delete s vs` do Haskell.
(define (apply-s s sc)
  (scheme-t (scheme-t-vars sc)
            (apply-t (filtra (lambda (par)
                               (not (esta? (car par) (scheme-t-vars sc))))
                             s)
                     (scheme-t-tipo sc))))

(define (apply-env s env)
  (mapeia (lambda (par) (cons (car par) (apply-s s (cdr par)))) env))

;; compose s1 s2 == composeSubst s1 s2 == aplica s2, depois s1
;;
;; `M.map (applyT s1) s2 `M.union` s1`, e o `M.union` do Haskell é
;; LEFT-BIASED: as entradas de s2 (já mapeadas) vencem as de s1. Com busca
;; pela primeira ocorrência, `append` dá o mesmo resultado.
;;
;; A ORDEM desta composição é o bug clássico de implementações de
;; Hindley-Milner: compor ao contrário produz um unificador que não é o mais
;; geral, e o sintoma aparece longe da causa — tipicamente num programa que
;; devia inferir `forall a. a -> a` e infere `Int -> Int`.
(define (compose s1 s2)
  (append (mapeia (lambda (par) (cons (car par) (apply-t s1 (cdr par)))) s2)
          s1))

(define (compose* . ss)
  (dobra-direita compose '() ss))

;; O resultado é ORDENADO e sem repetição, porque o Haskell usa `Data.Set` e o
;; `S.toList` dele devolve em ordem crescente. É isso que fixa a ordem do
;; `forall t2 t3 t4`.
;;
;; A ordem é `string<?`, então "t10" vem ANTES de "t2" — como em Haskell, cujo
;; `Set String` também ordena lexicograficamente. Parece errado e está certo:
;; trocar por ordem numérica quebraria a igualdade byte a byte.
(define (ftv-bruto t)
  (cond ((tv? t) (list (tv-nome t)))
        ((fun? t) (append (ftv-bruto (fun-de t)) (ftv-bruto (fun-para t))))
        (else '())))

(define (ftv t)
  (ordena string<? (sem-repeticao (ftv-bruto t))))

(define (ftv-scheme sc)
  (filtra (lambda (v) (not (esta? v (scheme-t-vars sc))))
          (ftv (scheme-t-tipo sc))))

(define (ftv-env env)
  (ordena string<?
          (sem-repeticao
           (concatena (mapeia (lambda (par) (ftv-scheme (cdr par))) env)))))

;; Fecha as variáveis livres do tipo que NÃO aparecem no ambiente. A condição
;; sobre o ambiente é o que impede generalizar a variável de um parâmetro de
;; função — seria incorreto, porque quem escolhe o tipo dela é o chamador.
(define (generalize env t)
  (let ((livres (ftv-env env)))
    (scheme-t (filtra (lambda (v) (not (esta? v livres))) (ftv t)) t)))

(define (pt paren t)
  (cond ((eq? t 'int) "Int")
        ((eq? t 'bool) "Bool")
        ((tv? t) (tv-nome t))
        ((fun? t)
         (let ((interno (string-append (pt #t (fun-de t)) " -> "
                                       (pt #f (fun-para t)))))
           (if paren (string-append "(" interno ")") interno)))
        (else "?")))

(define (pretty-type t) (pt #f t))

(define (pretty-scheme sc)
  (if (null? (scheme-t-vars sc))
      (pretty-type (scheme-t-tipo sc))
      (string-append "forall " (junta (scheme-t-vars sc) " ") ". "
                     (pretty-type (scheme-t-tipo sc)))))

;; O teste de ocorrência é o que impede construir um tipo infinito. Sem ele,
;; `\x -> x x` unificaria `a` com `a -> b` e a inferência entraria em laço — ou
;; devolveria um tipo cíclico que estoura a pilha só na hora de imprimir.
;;
;; O porte em Prolog mostrou que isso NÃO é de graça em linguagem nenhuma: o
;; `=/2` de Prolog, que é unificação embutida, também não faz o teste.
(define (liga-var v t)
  (cond ((and (tv? t) (string=? (tv-nome t) v)) '())
        ((esta? v (ftv t))
         (falha (string-append "tipo infinito: " v " ocorre em "
                               (pretty-type t))))
        (else (list (cons v t)))))

;; Unificação com teste de ocorrência, como o Haskell faz à mão.
;;
;; A ordem dos ramos importa: os dois casos de variável vêm DEPOIS do caso de
;; função, porque uma variável unifica com qualquer coisa e testá-la antes
;; engoliria o caso estrutural.
(define (unify a b)
  (cond ((and (eq? a 'int) (eq? b 'int)) '())
        ((and (eq? a 'bool) (eq? b 'bool)) '())
        ((and (fun? a) (fun? b))
         (let* ((s1 (unify (fun-de a) (fun-de b)))
                (s2 (unify (apply-t s1 (fun-para a))
                           (apply-t s1 (fun-para b)))))
           (compose s2 s1)))
        ((tv? a) (liga-var (tv-nome a) b))
        ((tv? b) (liga-var (tv-nome b) a))
        (else (falha (string-append "nao consegui unificar "
                                    (pretty-type a) " com "
                                    (pretty-type b))))))

;; ===========================================================================
;; INFERÊNCIA — Algoritmo W, espelho de Infer.hs
;; ===========================================================================
;;
;; O contador de variáveis frescas é uma variável mutável de topo, como a
;; caixa do porte em Racket. É ÚNICO para o programa inteiro: o `inferProgram`
;; roda todas as declarações num só `runInfer`, e é por isso que o primeiro
;; tipo de `composicao.fg` começa em `t2` e não em `t0`.

(define *contador* 0)

(define (fresh!)
  (let ((n *contador*))
    (set! *contador* (+ n 1))
    (tv (string-append "t" (num->txt n)))))

;; Uma variável fresca por variável quantificada, NA ORDEM da lista. É o que
;; permite usar a mesma função polimórfica em dois tipos diferentes no mesmo
;; programa.
(define (instantiate sc)
  (apply-t (mapeia (lambda (v) (cons v (fresh!))) (scheme-t-vars sc))
           (scheme-t-tipo sc)))

(define builtins
  (list (cons "print" (scheme-t '() (fun 'int 'int)))
        (cons "gc" (scheme-t '() (fun 'int 'int)))))

;; infer : env expr -> (values subst tipo)
(define (infer env e)
  (cond
   ((lit-int? e) (values '() 'int))
   ((lit-bool? e) (values '() 'bool))

   ((e-var? e)
    (let ((par (busca (e-var-nome e) env)))
      (if (not par)
          (falha (string-append "variavel nao definida: " (e-var-nome e)))
          (values '() (instantiate (cdr par))))))

   ((lam? e)
    (let ((t-v (fresh!)))
      (let-values (((s1 t1) (infer (cons (cons (lam-param e)
                                               (scheme-t '() t-v))
                                         env)
                                   (lam-corpo e))))
        (values s1 (fun (apply-t s1 t-v) t1)))))

   ((e-app? e)
    (let-values (((s1 tf) (infer env (e-app-f e))))
      (let-values (((s2 ta) (infer (apply-env s1 env) (e-app-a e))))
        (let* ((t-v (fresh!))
               (s3 (unify (apply-t s2 tf) (fun ta t-v))))
          (values (compose* s3 s2 s1) (apply-t s3 t-v))))))

   ((neg? e)
    (let-values (((s1 t1) (infer env (neg-e e))))
      (let ((s2 (unify t1 'int)))
        (values (compose s2 s1) 'int))))

   ((bin? e)
    (let-values (((s1 t1) (infer env (bin-a e))))
      (let-values (((s2 t2) (infer (apply-env s1 env) (bin-b e))))
        (let ((t1p (apply-t s2 t1))
              (op (bin-op e)))
          (cond
           ((esta? op '(add sub mul dv md))
            (let* ((sa (unify t1p 'int))
                   (sb (unify (apply-t sa t2) 'int)))
              (values (compose* sb sa s2 s1) 'int)))
           ((esta? op '(lt le gt ge))
            (let* ((sa (unify t1p 'int))
                   (sb (unify (apply-t sa t2) 'int)))
              (values (compose* sb sa s2 s1) 'bool)))
           (else
            ;; Igualdade UNIFICA os dois lados em vez de exigir Int: permite
            ;; comparar Bool com Bool, e a instrução EQ do bytecode já faz
            ;; isso. O que ela não permite é comparar Int com Bool, que é o
            ;; erro real.
            (let ((sa (unify t1p (apply-t s2 t2))))
              (values (compose* sa s2 s1) 'bool))))))))

   ((if-e? e)
    (let-values (((s1 tc) (infer env (if-e-c e))))
      (let* ((s2 (unify tc 'bool))
             (s12 (compose s2 s1))
             (env1 (apply-env s12 env)))
        (let-values (((s3 ta) (infer env1 (if-e-a e))))
          (let-values (((s4 tb) (infer (apply-env s3 env1) (if-e-b e))))
            (let ((s5 (unify (apply-t s4 ta) tb)))
              (values (compose* s5 s4 s3 s12) (apply-t s5 tb))))))))

   ((seq? e)
    (let-values (((s1 ignorado) (infer env (seq-a e))))
      (let-values (((s2 t2) (infer (apply-env s1 env) (seq-b e))))
        (values (compose s2 s1) t2))))

   ((let-e? e)
    (if (let-e-rec? e)
        ;; let rec: o nome entra no ambiente como MONOMÓRFICO (variável
        ;; fresca) enquanto o próprio rhs é inferido, e só depois é
        ;; generalizado. Generalizar antes permitiria que a função usasse a si
        ;; mesma em dois tipos diferentes, o que Hindley-Milner não garante
        ;; decidível.
        (let ((t-v (fresh!)))
          (let-values (((s1 t1) (infer (cons (cons (let-e-nome e)
                                                   (scheme-t '() t-v))
                                             env)
                                       (let-e-rhs e))))
            (let* ((s2 (unify (apply-t s1 t-v) t1))
                   (s (compose s2 s1))
                   (env1 (apply-env s env))
                   (sc (generalize env1 (apply-t s t1))))
              (let-values (((s3 t3) (infer (cons (cons (let-e-nome e) sc) env1)
                                           (let-e-corpo e))))
                (values (compose s3 s) t3)))))
        ;; let NÃO recursivo: generaliza o tipo do rhs ANTES de ligar o nome,
        ;; que é de onde vem o polimorfismo do let.
        (let-values (((s1 t1) (infer env (let-e-rhs e))))
          (let* ((env1 (apply-env s1 env))
                 (sc (generalize env1 t1)))
            (let-values (((s2 t2) (infer (cons (cons (let-e-nome e) sc) env1)
                                         (let-e-corpo e))))
              (values (compose s2 s1) t2))))))

   (else (falha "expressao desconhecida na inferencia"))))

(define (infer-decl env d)
  (let ((corpo (enrola-lams (decl-params d) (decl-corpo d))))
    (if (decl-rec? d)
        (let ((t-v (fresh!)))
          (let-values (((s1 t1) (infer (cons (cons (decl-nome d)
                                                   (scheme-t '() t-v))
                                             env)
                                       corpo)))
            (let* ((s2 (unify (apply-t s1 t-v) t1))
                   (s (compose s2 s1)))
              (generalize (apply-env s env) (apply-t s t1)))))
        (let-values (((s1 t1) (infer env corpo)))
          (generalize (apply-env s1 env) t1)))))

;; Declarações são processadas EM ORDEM: uma função só vê as anteriores. É
;; escolha e não limitação acidental — torna a inferência um passe único e
;; obriga a declarar antes de usar.
(define (infer-programa decls)
  (set! *contador* 0)
  (let laco ((env builtins) (ds decls) (acc '()))
    (if (null? ds)
        (reverse acc)
        (let* ((d (car ds))
               (sc (tentando
                    (lambda () (infer-decl env d))
                    (lambda (msg)
                      (falha (string-append "em '" (decl-nome d) "': " msg))))))
          (laco (cons (cons (decl-nome d) sc) env)
                (cdr ds)
                (cons (cons (decl-nome d) sc) acc))))))

;; ===========================================================================
;; PONTO DE ENTRADA
;; ===========================================================================

(define (le-arquivo-inteiro caminho)
  ;; R7RS não tem "leia o arquivo todo numa string". `read-string` existe mas
  ;; pede um tamanho; ler caractere a caractere até `eof-object?` é o caminho
  ;; portável, e para arquivos de teste de algumas centenas de bytes o custo é
  ;; irrelevante.
  (if (not (file-exists? caminho))
      (falha (string-append caminho ": nao consegui ler o arquivo"))
      (call-with-input-file caminho
        (lambda (porta)
          (let laco ((acc '()))
            (let ((c (read-char porta)))
              (if (eof-object? c)
                  (list->string (reverse acc))
                  (laco (cons c acc)))))))))

;; `frontend` é o caminho comum de `check` e `types`, pelo mesmo motivo que no
;; `Main.hs`: as duas leem, lexam, parseiam, exigem `main` e inferem — e só
;; divergem no que IMPRIMEM.
;;
;; Ter um só lugar para isso importa: o `ports/verifica.sh` compara `types`
;; nos casos de sucesso e `check` nos de erro. Com a checagem de `main` só no
;; caminho de `types`, o caso `sem_main.fg` passaria sem verificar nada — foi
;; exatamente o defeito que o porte em Prolog teve.
(define (frontend caminho)
  (let* ((src (le-arquivo-inteiro caminho))
         (decls (parse-programa (tokenize src))))
    ;; "o programa precisa de main" é regra de boa-formação do PROGRAMA, não
    ;; do backend — então é verificada aqui, antes da inferência, e a mensagem
    ;; cita o caminho do arquivo.
    (if (not (acha (lambda (d) (string=? (decl-nome d) "main")) decls))
        (falha (string-append caminho
                              ": o programa precisa de uma declaracao 'main'"))
        (let ((tipos (tentando
                      (lambda () (infer-programa decls))
                      (lambda (msg)
                        (falha (string-append "erro de tipo: " msg))))))
          (values decls tipos)))))

(define (uso)
  (display "uso: forge-check.scm {check|types|version} <prog.fg>\n"
           (current-error-port))
  (sair 64))

(define (principal args)
  (tentando
   (lambda ()
     (cond
      ((and (= (length args) 1) (string=? (car args) "version"))
       (display "forge-scheme (porte do verificador)\n"))

      ((and (= (length args) 2) (string=? (car args) "types"))
       (let-values (((ignorado tipos) (frontend (car (cdr args)))))
         (para-cada (lambda (par)
                      (display (car par))
                      (display " : ")
                      (display (pretty-scheme (cdr par)))
                      (newline))
                    tipos)))

      ((and (= (length args) 2) (string=? (car args) "check"))
       (let-values (((decls ignorado) (frontend (car (cdr args)))))
         (display "ok: ")
         (display (num->txt (length decls)))
         (display " declaracoes, tipos conferem")
         (newline)))

      (else (uso))))
   (lambda (msg)
     (display "forge: " (current-error-port))
     (display msg (current-error-port))
     (newline (current-error-port))
     (sair 1))))

;; ===========================================================================
;; OS ARGUMENTOS, E A UNICA INCOMPATIBILIDADE QUE SOBROU
;; ===========================================================================
;;
;; `(command-line)` e funcao do R7RS, e as duas implementacoes devolvem coisas
;; DIFERENTES:
;;
;;     Guile:  ("forge-check.scm" "types" "arit.fg")
;;     MIT:    ("mit-scheme" "--quiet" "--load" "forge-check.scm" "--"
;;              "types" "arit.fg")
;;
;; Medido, nao suposto. O MIT devolve o argv do PROCESSO inteiro, com as
;; opcoes do interpretador; o Guile devolve o script e o que vem depois dele.
;;
;; As duas estao dentro do padrao: o R7RS diz que `command-line` devolve "a
;; linha de comando passada ao processo" e deixa o conteudo a cargo da
;; implementacao. Nao ha o que consertar -- ha o que contornar.
;;
;; O ironico: das onze funcoes de biblioteca que este arquivo escreve a mao
;; para nao depender da implementacao, nenhuma era `command-line`. A
;; incompatibilidade que sobrou esta justamente na funcao que o padrao
;; define e que eu assumi portavel.
;;
;; ## O contorno: varredura pelo verbo
;;
;; Em vez de cortar um numero fixo de elementos do inicio, procura-se o
;; PRIMEIRO que seja um dos tres verbos conhecidos. Funciona nas duas
;; implementacoes sem saber nada sobre nenhuma delas.
;;
;; O limite disso esta dito: se um dia um ARQUIVO se chamasse `types.fg`, e
;; viesse antes do verbo na linha, a varredura o confundiria com o verbo. Nao
;; acontece aqui porque o verbo sempre vem primeiro -- e esta escrito para que
;; a proxima pessoa saiba que a suposicao existe.

(define verbos '("check" "types" "version"))

(define (argumentos-do-usuario todos)
  (cond ((null? todos) '())
        ((esta? (car todos) verbos) todos)
        (else (argumentos-do-usuario (cdr todos)))))

(principal (argumentos-do-usuario (command-line)))
