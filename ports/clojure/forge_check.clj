;; forge_check.clj -- o verificador de tipos do forge em Clojure.
;;
;;     clojure ports/clojure/forge_check.clj types prog.fg
;;     bash    ports/clojure/roda.sh types prog.fg
;;
;; Oitavo porte. Mesmo contrato: saida BYTE A BYTE identica a referencia em
;; Haskell nos 23 casos, incluindo os nomes das variaveis de tipo e o texto
;; exato das mensagens de erro.
;;
;; ## A pergunta que este porte responde, e que nenhum dos outros sete responde
;;
;; Ja ha tres Lisps aqui. Racket respondeu "quanto do algoritmo depende do
;; sistema de tipos de quem o escreve"; Common Lisp respondeu "quanto custa nao
;; ter casamento de padrao". Repetir uma delas seria so mais um do mesmo.
;;
;; Clojure traz duas restricoes que nenhuma das outras sete linguagens tem, e
;; as duas sao MEDIDAS e nao citadas:
;;
;;   1. O runtime nao elimina chamada de cauda. A JVM nao tem TCO, e Clojure
;;      nao finge que tem: `recur` e explicito e so funciona em posicao de
;;      cauda. Medido nesta maquina, recursao nao-cauda estoura entre 4968 e
;;      5000 quadros -- um limite que OCaml, F#, SML, Haskell, Racket, Scheme e
;;      Common Lisp nao tem na mesma faixa.
;;
;;   2. Mutacao e explicita e desencorajada. O porte Racket usa uma CAIXA
;;      (`box`) para o contador de variaveis frescas, e explica que e mutacao
;;      local invisivel de fora. Em Clojure o equivalente e um `atom`, que e
;;      transacional e thread-safe -- e que a comunidade evita por reflexo.
;;
;; ## O que eu esperava, e o que aconteceu
;;
;; Eu esperava que o limite de pilha mordesse. Algoritmo W e recursao sobre a
;; arvore, `unify` desce por tipos encadeados, e 5000 quadros nao e muito.
;;
;; NAO MORDEU, e a razao e informativa: a profundidade da recursao e
;; proporcional a PROFUNDIDADE DA ARVORE, nao ao tamanho do programa. Os 23
;; casos de teste tem arvores de dezenas de niveis, nao de milhares.
;;
;; Onde morderia: um programa com milhares de `;` encadeados. O `;` associa a
;; direita, entao `a; b; c; ...` aninha `seq` linearmente no tamanho do
;; arquivo -- e e o parser, nao a inferencia, que estoura primeiro.
;;
;; ## E o numero que eu escrevi aqui primeiro estava ERRADO
;;
;; A primeira versao deste comentario afirmava "com 6000 expressoes encadeadas
;; o porte estoura, e com 3000 nao". Eu tinha medido o limite BRUTO de quadros
;; (entre 4968 e 5000, com uma funcao de um quadro por nivel) e simplesmente
;; transportei o numero.
;;
;; O `ports/clojure/limite.sh` mediu a coisa de verdade:
;;
;;     referencia Haskell   20000 encadeados: ok
;;     porte Clojure        aguenta 960, estoura em 1024
;;     maior caso de tests/ 5 expressoes encadeadas
;;
;; Cinco vezes menos do que eu disse. A razao e que o parser gasta VARIOS
;; quadros da JVM por nivel da linguagem -- `parse-expr` chama `parse-seq`, que
;; chama `parse-cmp`, `parse-add`, `parse-mul`, `parse-unaria`, `parse-app`,
;; `parse-atomo` -- entao ~1000 niveis de `;` consomem os ~5000 quadros
;; disponiveis.
;;
;; A folga real e de 192x sobre o maior caso de teste. E confortavel, e agora e
;; CONHECIDA em vez de presumida.
;;
;; Vale mais que a correcao: eu transportei um numero medido de um contexto
;; para outro sem verificar se a razao de quadros por nivel era a mesma. Era a
;; mesma MEDICAO, aplicada ao problema errado.
;;
;; ## Sem `match`, e sem fingir que tem
;;
;; `clojure.core.match` e biblioteca externa, e este projeto nao baixa nada.
;; Entao a AST e um MAPA com `:tag`, e o despacho e `case` sobre essa chave.
;;
;; E a mesma situacao do porte em Common Lisp, com uma diferenca a favor:
;; desestruturacao de mapa (`{:keys [f a]}`) recupera parte da legibilidade que
;; o `match` do Racket da. A regra de aplicacao fica:
;;
;;     :app (let [{:keys [f a]} e] ...)
;;
;; contra o `(e-app f a)` do Racket. Perde-se a verificacao de aridade do
;; padrao -- um `:tag` escrito errado nao e erro, e cai no `case` default.
;;
;; ## Representacao
;;
;;     tipo     ::= :int | :bool | [:tv nome] | [:fun a b]
;;     esquema  ::= {:vars [nomes] :tipo t}
;;     subst    ::= vetor de [nome tipo], busca na PRIMEIRA ocorrencia
;;     ambiente ::= vetor de [nome esquema]
;;
;; Vetores de pares e nao mapas, de proposito, pelo MESMO motivo do porte
;; Racket: o `composeSubst` do Haskell e um `M.union` left-biased, e com busca
;; pela primeira ocorrencia o `into` de dois vetores da exatamente isso. Um
;; mapa de Clojure exigiria decidir a ordem de fusao a mao, que e o bug
;; classico desta implementacao.

(ns forge-check
  (:require [clojure.string :as str]))

;; ===========================================================================
;; ERRO
;; ===========================================================================
;;
;; O erro atravessa duas camadas de contexto: a inferencia de uma declaracao
;; acrescenta "em 'nome':", e o topo acrescenta "forge: ". Por isso e um
;; `ex-info` com marca propria, e nao um `Exception` qualquer -- um
;; `catch Exception` apanharia tambem os erros do runtime, e a mensagem
;; resultante nao seria a da referencia.

(defn falha [msg]
  (throw (ex-info msg {:forge true})))

(defn forge-erro? [e]
  (and (instance? clojure.lang.ExceptionInfo e) (:forge (ex-data e))))

;; ===========================================================================
;; LEXICO
;; ===========================================================================
;;
;; A ordem dos simbolos de dois caracteres ANTES dos de um e significativa: se
;; `<` fosse testado antes de `<=`, a entrada `<=` lexaria como `<` seguido de
;; `=` e o erro apareceria no parser, longe da causa.

(def simbolos-duplos ["<=" ">=" "==" "!=" "->"])
(def simbolos-simples ["\\" "+" "-" "*" "/" "%" "<" ">" "=" "(" ")" ";"])
(def palavras-chave #{"let" "rec" "in" "if" "then" "else" "true" "false"})

(defn alpha? [c] (or (Character/isLetter ^char c) (= c \_)))
(defn alnum? [c] (or (Character/isLetterOrDigit ^char c) (= c \_) (= c \')))
(defn digito? [c] (Character/isDigit ^char c))

;; `loop/recur` e nao recursao comum: o lexico percorre o arquivo inteiro, e
;; esta e a unica parte do porte cuja profundidade seria proporcional ao
;; TAMANHO do arquivo em vez da profundidade da arvore. Com `recur` a pilha
;; nao cresce.
(defn tokenize [s]
  (let [n (count s)]
    (loop [i 0 acc (transient [])]
      (cond
        (>= i n) (persistent! acc)

        ;; Comentario de linha, ANTES do simbolo `-`: um `--` lido como dois
        ;; menos faria `-- comentario` virar expressao, e o erro falaria de
        ;; sintaxe numa linha que e prosa.
        (and (< (inc i) n) (= (nth s i) \-) (= (nth s (inc i)) \-))
        (recur (loop [j i] (if (or (>= j n) (= (nth s j) \newline)) j (recur (inc j))))
               acc)

        (Character/isWhitespace ^char (nth s i)) (recur (inc i) acc)

        (digito? (nth s i))
        (let [j (loop [j i] (if (and (< j n) (digito? (nth s j))) (recur (inc j)) j))]
          (recur j (conj! acc [:int (bigint (subs s i j))])))

        (alpha? (nth s i))
        (let [j (loop [j i] (if (and (< j n) (alnum? (nth s j))) (recur (inc j)) j))
              w (subs s i j)]
          (recur j (conj! acc [(if (palavras-chave w) :kw :ident) w])))

        :else
        (let [casa (fn [lista]
                     (first (filter #(and (<= (+ i (count %)) n)
                                          (= % (subs s i (+ i (count %)))))
                                    lista)))
              achou (or (casa simbolos-duplos) (casa simbolos-simples))]
          (if achou
            (recur (+ i (count achou)) (conj! acc [:sym achou]))
            (falha (str "caractere inesperado " (nth s i)))))))))

;; ===========================================================================
;; SINTAXE -- descida recursiva sobre o vetor de tokens
;; ===========================================================================
;;
;; Cada funcao devolve `[arvore resto]`. O Racket usa `define-values` e o
;; Haskell uma monada de estado; aqui e desestruturacao de vetor, que da a
;; mesma legibilidade sem nenhuma das duas.

(defn espia [ts] (if (seq ts) (first ts) [:eof nil]))
(defn tipo-tok [t] (nth t 0))
(defn val-tok [t] (nth t 1))
(defn sym? [t v] (and (= (tipo-tok t) :sym) (= (val-tok t) v)))
(defn kw? [t v] (and (= (tipo-tok t) :kw) (= (val-tok t) v)))

(defn exige-sym [ts v]
  (if (sym? (espia ts) v) (rest ts) (falha (str "esperava '" v "'"))))

(defn exige-kw [ts v]
  (if (kw? (espia ts) v) (rest ts) (falha (str "esperava '" v "'"))))

(defn exige-ident [ts]
  (if (= (tipo-tok (espia ts)) :ident)
    [(val-tok (espia ts)) (rest ts)]
    (falha "esperava um identificador")))

(declare parse-expr parse-atomo)

(defn enrola-lams [params corpo]
  (reduce (fn [c p] {:tag :lam :param p :corpo c}) corpo (reverse params)))

(defn parse-params [ts]
  (loop [ts ts acc []]
    (if (= (tipo-tok (espia ts)) :ident)
      (recur (rest ts) (conj acc (val-tok (espia ts))))
      [acc ts])))

(defn parse-decl [ts]
  (let [rec? (kw? (espia ts) "rec")
        ts1 (if rec? (rest ts) ts)
        [nome ts2] (exige-ident ts1)
        [params ts3] (parse-params ts2)
        ts4 (exige-sym ts3 "=")
        [corpo ts5] (parse-expr ts4)]
    [{:rec? rec? :nome nome :params params :corpo corpo} ts5]))

;; Nenhum separador entre declaracoes de topo: uma expressao so pode ser
;; ESTENDIDA por operador infixo ou por aplicacao, e `let` nao inicia um atomo.
;; Entao encontrar `let` ao fim de um corpo so pode ser declaracao nova.
(defn parse-programa [ts]
  (loop [ts ts acc []]
    (if (kw? (espia ts) "let")
      (let [[d ts2] (parse-decl (rest ts))]
        (recur ts2 (conj acc d)))
      acc)))

(def rel-ops {"<" :lt "<=" :le ">" :gt ">=" :ge "==" :eq "!=" :ne})
(def add-ops {"+" :add "-" :sub})
(def mul-ops {"*" :mul "/" :dv "%" :md})

(defn parse-binaria-esquerda [ts proximo tabela]
  (let [[l ts1] (proximo ts)]
    (loop [l l ts ts1]
      (let [t (espia ts)
            op (and (= (tipo-tok t) :sym) (tabela (val-tok t)))]
        (if op
          (let [[r ts2] (proximo (rest ts))]
            (recur {:tag :bin :op op :a l :b r} ts2))
          [l ts])))))

;; `comeca-atomo?` e o `startsAtom` do Haskell, e existe para que `f x` seja
;; aplicacao e `f + x` nao seja.
(defn comeca-atomo? [t]
  (or (= (tipo-tok t) :int) (= (tipo-tok t) :ident)
      (kw? t "true") (kw? t "false") (sym? t "(")))

(defn parse-app [ts]
  (let [[f ts1] (parse-atomo ts)]
    (loop [f f ts ts1]
      (if (comeca-atomo? (espia ts))
        (let [[a ts2] (parse-atomo ts)]
          (recur {:tag :app :f f :a a} ts2))
        [f ts]))))

(defn parse-unaria [ts]
  (if (sym? (espia ts) "-")
    (let [[e ts1] (parse-unaria (rest ts))]
      [{:tag :neg :e e} ts1])
    (parse-app ts)))

(defn parse-mul [ts] (parse-binaria-esquerda ts parse-unaria mul-ops))
(defn parse-add [ts] (parse-binaria-esquerda ts parse-mul add-ops))

;; Comparacoes NAO associam: `a < b < c` e erro de sintaxe, e nao um
;; encadeamento silenciosamente errado como em C.
(defn parse-cmp [ts]
  (let [[l ts1] (parse-add ts)
        t (espia ts1)
        op (and (= (tipo-tok t) :sym) (rel-ops (val-tok t)))]
    (if op
      (let [[r ts2] (parse-add (rest ts1))]
        [{:tag :bin :op op :a l :b r} ts2])
      [l ts1])))

;; `;` associa a DIREITA e tem a precedencia mais baixa.
(defn parse-seq [ts]
  (let [[l ts1] (parse-cmp ts)]
    (if (sym? (espia ts1) ";")
      (let [[r ts2] (parse-expr (rest ts1))]
        [{:tag :seq :a l :b r} ts2])
      [l ts1])))

(defn parse-expr [ts]
  (let [t (espia ts)]
    (cond
      (kw? t "if")
      (let [[c ts1] (parse-expr (rest ts))
            ts2 (exige-kw ts1 "then")
            [a ts3] (parse-expr ts2)
            ts4 (exige-kw ts3 "else")
            [b ts5] (parse-expr ts4)]
        [{:tag :if :c c :a a :b b} ts5])

      (kw? t "let")
      (let [ts0 (rest ts)
            rec? (kw? (espia ts0) "rec")
            ts1 (if rec? (rest ts0) ts0)
            [nome ts2] (exige-ident ts1)
            [params ts3] (parse-params ts2)
            ts4 (exige-sym ts3 "=")
            [rhs ts5] (parse-expr ts4)
            ts6 (exige-kw ts5 "in")
            [corpo ts7] (parse-expr ts6)]
        ;; Os parametros sao currificados AQUI, ao contrario das declaracoes de
        ;; topo: um `let` local nunca e alvo de CALL direto, entao a aridade
        ;; nao precisa ser preservada.
        [{:tag :let :rec? rec? :nome nome
          :rhs (enrola-lams params rhs) :corpo corpo} ts7])

      (sym? t "\\")
      (let [[x ts1] (exige-ident (rest ts))
            ts2 (exige-sym ts1 "->")
            [corpo ts3] (parse-expr ts2)]
        [{:tag :lam :param x :corpo corpo} ts3])

      :else (parse-seq ts))))

(defn parse-atomo [ts]
  (let [t (espia ts)]
    (cond
      (= (tipo-tok t) :int) [{:tag :int :v (val-tok t)} (rest ts)]
      (kw? t "true") [{:tag :bool :v true} (rest ts)]
      (kw? t "false") [{:tag :bool :v false} (rest ts)]
      (= (tipo-tok t) :ident) [{:tag :var :nome (val-tok t)} (rest ts)]
      (sym? t "(") (let [[e ts1] (parse-expr (rest ts))]
                     [e (exige-sym ts1 ")")])
      :else (falha "esperava uma expressao"))))

;; ===========================================================================
;; TIPOS, SUBSTITUICOES E UNIFICACAO -- espelho de Types.hs
;; ===========================================================================

(defn busca
  "Primeira ocorrencia, que e o que torna `into` equivalente ao `M.union`
  left-biased do Haskell."
  [pares k]
  (some (fn [[a b]] (when (= a k) b)) pares))

(defn apply-t [s t]
  (cond
    (and (vector? t) (= (nth t 0) :tv))
    (let [v (busca s (nth t 1))] (if v v t))
    (and (vector? t) (= (nth t 0) :fun))
    [:fun (apply-t s (nth t 1)) (apply-t s (nth t 2))]
    :else t))

;; As variaveis quantificadas sao REMOVIDAS da substituicao antes de aplicar:
;; elas estao ligadas pelo proprio esquema, e substitui-las seria captura de
;; variavel. E o `foldr M.delete s vs` do Haskell.
(defn apply-s [s sc]
  {:vars (:vars sc)
   :tipo (apply-t (filterv (fn [[v _]] (not (some #{v} (:vars sc)))) s)
                  (:tipo sc))})

(defn apply-env [s env]
  (mapv (fn [[n sc]] [n (apply-s s sc)]) env))

;; compose s1 s2 == aplica s2, depois s1.
;;
;; `M.map (applyT s1) s2 `M.union` s1`, e o `M.union` do Haskell e
;; LEFT-BIASED: as entradas de s2 (ja mapeadas) vencem as de s1.
;;
;; A ORDEM desta composicao e o bug classico de implementacoes de
;; Hindley-Milner: compor ao contrario produz um unificador que nao e o mais
;; geral, e o sintoma aparece longe da causa -- tipicamente num programa que
;; devia inferir `forall a. a -> a` e infere `Int -> Int`.
(defn compose [s1 s2]
  (into (mapv (fn [[v t]] [v (apply-t s1 t)]) s2) s1))

(defn compose* [& ss]
  (reduce compose [] (reverse ss)))

(defn ftv-bruto [t]
  (cond
    (and (vector? t) (= (nth t 0) :tv)) [(nth t 1)]
    (and (vector? t) (= (nth t 0) :fun))
    (into (ftv-bruto (nth t 1)) (ftv-bruto (nth t 2)))
    :else []))

;; O resultado e ORDENADO e sem repeticao, porque o Haskell usa `Data.Set` e o
;; `S.toList` dele devolve em ordem crescente. E isso que fixa a ordem do
;; `forall t2 t3 t4`.
(defn ftv [t] (vec (sort (distinct (ftv-bruto t)))))

(defn ftv-scheme [sc]
  (filterv (fn [v] (not (some #{v} (:vars sc)))) (ftv (:tipo sc))))

(defn ftv-env [env]
  (vec (sort (distinct (mapcat (fn [[_ sc]] (ftv-scheme sc)) env)))))

;; Fecha as variaveis livres do tipo que NAO aparecem no ambiente. A condicao
;; sobre o ambiente e o que impede generalizar a variavel de um parametro de
;; funcao -- seria incorreto, porque quem escolhe o tipo dela e o chamador.
(defn generalize [env t]
  (let [livres (set (ftv-env env))]
    {:vars (filterv (complement livres) (ftv t)) :tipo t}))

(defn pt [paren t]
  (cond
    (= t :int) "Int"
    (= t :bool) "Bool"
    (= (nth t 0) :tv) (nth t 1)
    :else (let [interno (str (pt true (nth t 1)) " -> " (pt false (nth t 2)))]
            (if paren (str "(" interno ")") interno))))

(defn pretty-type [t] (pt false t))

(defn pretty-scheme [sc]
  (if (empty? (:vars sc))
    (pretty-type (:tipo sc))
    (str "forall " (str/join " " (:vars sc)) ". " (pretty-type (:tipo sc)))))

(declare unify)

;; O teste de ocorrencia e o que impede construir um tipo infinito. Sem ele,
;; `\x -> x x` unificaria `a` com `a -> b` e a inferencia entraria em laco --
;; ou devolveria um tipo ciclico que estoura a pilha so na hora de imprimir.
(defn liga-var [v t]
  (cond
    (= t [:tv v]) []
    (some #{v} (ftv t)) (falha (str "tipo infinito: " v " ocorre em " (pretty-type t)))
    :else [[v t]]))

(defn tv? [t] (and (vector? t) (= (nth t 0) :tv)))
(defn fun? [t] (and (vector? t) (= (nth t 0) :fun)))

(defn unify [a b]
  (cond
    (and (= a :int) (= b :int)) []
    (and (= a :bool) (= b :bool)) []
    (and (fun? a) (fun? b))
    (let [s1 (unify (nth a 1) (nth b 1))
          s2 (unify (apply-t s1 (nth a 2)) (apply-t s1 (nth b 2)))]
      (compose s2 s1))
    (tv? a) (liga-var (nth a 1) b)
    (tv? b) (liga-var (nth b 1) a)
    :else (falha (str "nao consegui unificar " (pretty-type a)
                      " com " (pretty-type b)))))

;; ===========================================================================
;; INFERENCIA -- Algoritmo W, espelho de Infer.hs
;; ===========================================================================
;;
;; O contador de variaveis frescas e um ATOM.
;;
;; O porte Racket usa uma `box` e explica que e mutacao local, invisivel de
;; fora. O `atom` de Clojure e a mesma ideia com garantia a mais que aqui nao
;; serve para nada -- ele e thread-safe, e este programa e sequencial.
;;
;; Vale registrar o que NAO foi feito: a alternativa purista seria passar o
;; contador como terceiro valor de retorno em cada regra, o que faria cada
;; chamada desempacotar tres coisas em vez de duas. O Haskell esconde isso numa
;; `StateT Int`; Clojure nao tem monada de estado na biblioteca padrao, e
;; escrever uma para este programa seria mais codigo que o algoritmo.
;;
;; O contador e UNICO para o programa inteiro: o `inferProgram` roda todas as
;; declaracoes num so `runInfer`, e e por isso que o primeiro tipo de
;; `composicao.fg` comeca em `t2` e nao em `t0`.

(def contador (atom 0))

(defn fresh! []
  (let [n @contador]
    (reset! contador (inc n))
    [:tv (str "t" n)]))

;; Uma variavel fresca por variavel quantificada, NA ORDEM da lista. E o que
;; permite usar a mesma funcao polimorfica em dois tipos diferentes no mesmo
;; programa.
(defn instantiate [sc]
  (apply-t (mapv (fn [v] [v (fresh!)]) (:vars sc)) (:tipo sc)))

(def builtins
  [["print" {:vars [] :tipo [:fun :int :int]}]
   ["gc" {:vars [] :tipo [:fun :int :int]}]])

(defn infer [env e]
  (case (:tag e)
    :int [[] :int]
    :bool [[] :bool]

    :var (let [sc (busca env (:nome e))]
           (when-not sc (falha (str "variavel nao definida: " (:nome e))))
           [[] (instantiate sc)])

    :lam (let [tv (fresh!)
               [s1 t1] (infer (into [[(:param e) {:vars [] :tipo tv}]] env) (:corpo e))]
           [s1 [:fun (apply-t s1 tv) t1]])

    :app (let [[s1 tf] (infer env (:f e))
               [s2 ta] (infer (apply-env s1 env) (:a e))
               tv (fresh!)
               s3 (unify (apply-t s2 tf) [:fun ta tv])]
           [(compose* s3 s2 s1) (apply-t s3 tv)])

    :neg (let [[s1 t1] (infer env (:e e))
               s2 (unify t1 :int)]
           [(compose s2 s1) :int])

    :bin (let [[s1 t1] (infer env (:a e))
               [s2 t2] (infer (apply-env s1 env) (:b e))
               t1p (apply-t s2 t1)
               op (:op e)]
           (cond
             (#{:add :sub :mul :dv :md} op)
             (let [sa (unify t1p :int)
                   sb (unify (apply-t sa t2) :int)]
               [(compose* sb sa s2 s1) :int])

             (#{:lt :le :gt :ge} op)
             (let [sa (unify t1p :int)
                   sb (unify (apply-t sa t2) :int)]
               [(compose* sb sa s2 s1) :bool])

             ;; Igualdade UNIFICA os dois lados em vez de exigir Int: permite
             ;; comparar Bool com Bool, e a instrucao EQ do bytecode ja faz
             ;; isso. O que ela nao permite e comparar Int com Bool, que e o
             ;; erro real.
             :else
             (let [sa (unify t1p (apply-t s2 t2))]
               [(compose* sa s2 s1) :bool])))

    :if (let [[s1 tc] (infer env (:c e))
              s2 (unify tc :bool)
              s12 (compose s2 s1)
              env1 (apply-env s12 env)
              [s3 ta] (infer env1 (:a e))
              [s4 tb] (infer (apply-env s3 env1) (:b e))
              s5 (unify (apply-t s4 ta) tb)]
          [(compose* s5 s4 s3 s12) (apply-t s5 tb)])

    :seq (let [[s1 _] (infer env (:a e))
               [s2 t2] (infer (apply-env s1 env) (:b e))]
           [(compose s2 s1) t2])

    :let
    (if (:rec? e)
      ;; let rec: o nome entra no ambiente como MONOMORFICO (variavel fresca)
      ;; enquanto o proprio rhs e inferido, e so depois e generalizado.
      ;; Generalizar antes permitiria que a funcao usasse a si mesma em dois
      ;; tipos diferentes, o que Hindley-Milner nao garante decidivel.
      (let [tv (fresh!)
            [s1 t1] (infer (into [[(:nome e) {:vars [] :tipo tv}]] env) (:rhs e))
            s2 (unify (apply-t s1 tv) t1)
            s (compose s2 s1)
            env1 (apply-env s env)
            sc (generalize env1 (apply-t s t1))
            [s3 t3] (infer (into [[(:nome e) sc]] env1) (:corpo e))]
        [(compose s3 s) t3])
      ;; let NAO recursivo: generaliza o tipo do rhs ANTES de ligar o nome, o
      ;; que e de onde vem o polimorfismo do let.
      (let [[s1 t1] (infer env (:rhs e))
            env1 (apply-env s1 env)
            sc (generalize env1 t1)
            [s2 t2] (infer (into [[(:nome e) sc]] env1) (:corpo e))]
        [(compose s2 s1) t2]))

    (falha (str "no desconhecido na AST: " (:tag e)))))

(defn infer-decl [env d]
  (let [corpo (enrola-lams (:params d) (:corpo d))]
    (if (:rec? d)
      (let [tv (fresh!)
            [s1 t1] (infer (into [[(:nome d) {:vars [] :tipo tv}]] env) corpo)
            s2 (unify (apply-t s1 tv) t1)
            s (compose s2 s1)]
        (generalize (apply-env s env) (apply-t s t1)))
      (let [[s1 t1] (infer env corpo)]
        (generalize (apply-env s1 env) t1)))))

;; Declaracoes sao processadas EM ORDEM: uma funcao so ve as anteriores. E
;; escolha e nao limitacao acidental -- torna a inferencia um passe unico e
;; obriga a declarar antes de usar.
(defn infer-programa [decls]
  (reset! contador 0)
  (loop [env builtins ds decls acc []]
    (if (empty? ds)
      acc
      (let [d (first ds)
            sc (try
                 (infer-decl env d)
                 (catch clojure.lang.ExceptionInfo ex
                   (if (forge-erro? ex)
                     (falha (str "em '" (:nome d) "': " (ex-message ex)))
                     (throw ex))))]
        (recur (into [[(:nome d) sc]] env) (rest ds)
               (conj acc [(:nome d) sc]))))))

;; ===========================================================================
;; PONTO DE ENTRADA
;; ===========================================================================
;;
;; `frontend` e o caminho comum de `check` e `types`: as duas leem, lexam,
;; parseiam, exigem `main` e inferem, e so divergem no que IMPRIMEM.
;;
;; Ter um so lugar para isso importa aqui mais que de costume: o
;; `ports/verifica.sh` compara `types` nos casos de sucesso e `check` nos de
;; erro. Com a checagem de `main` so no caminho de `types`, o caso
;; `sem_main.fg` passaria sem verificar nada -- foi exatamente o defeito que o
;; porte em Prolog teve.

(defn frontend [caminho]
  (let [src (try (slurp caminho)
                 (catch Exception _
                   (falha (str caminho ": nao consegui ler o arquivo"))))
        decls (parse-programa (tokenize src))]
    ;; "o programa precisa de main" e regra de boa-formacao do PROGRAMA, nao do
    ;; backend -- entao e verificada aqui, antes da inferencia, e a mensagem
    ;; cita o caminho do arquivo.
    (when-not (some #(= (:nome %) "main") decls)
      (falha (str caminho ": o programa precisa de uma declaracao 'main'")))
    (let [tipos (try
                  (infer-programa decls)
                  (catch clojure.lang.ExceptionInfo ex
                    (if (forge-erro? ex)
                      (falha (str "erro de tipo: " (ex-message ex)))
                      (throw ex))))]
      [decls tipos])))

(defn -main [& args]
  (try
    (case (first args)
      "version" (println "forge-clojure (porte do verificador)")
      "types" (let [[_ tipos] (frontend (second args))]
                (doseq [[n sc] tipos]
                  (println (str n " : " (pretty-scheme sc)))))
      "check" (let [[decls _] (frontend (second args))]
                (println (str "ok: " (count decls) " declaracoes, tipos conferem")))
      (do (binding [*out* *err*]
            (println "uso: forge_check.clj {check|types|version} <prog.fg>"))
          (System/exit 64)))
    (catch clojure.lang.ExceptionInfo ex
      (if (forge-erro? ex)
        (do (binding [*out* *err*] (println (str "forge: " (ex-message ex))))
            (flush)
            (System/exit 1))
        (throw ex)))))

(apply -main *command-line-args*)
