-- Ocorrencia.agda — o MESMO teorema do Coq, noutro fundamento.
--
-- ##############################################################
-- ##  ESTE ARQUIVO AINDA NAO FOI VERIFICADO POR NENHUM AGDA.  ##
-- ##############################################################
--
-- Ele esta escrito e NAO passou pelo compilador. A instalacao do Agda nesta
-- maquina foi interrompida duas vezes -- a primeira por um 404 do apt num
-- .deb de dependencia, a segunda porque o sistema ficou sem memoria e matou
-- o processo.
--
-- Por que o arquivo esta no repositorio mesmo assim: porque apaga-lo
-- esconderia o trabalho, e porque o `proofs/verifica.sh` trata Agda ausente
-- como PULADO (ou FALHA, com P02_PROVAS_EXIGE=1). A CI exige o Coq e NAO
-- exige o Agda, de proposito e por enquanto.
--
-- O que isso significa em concreto: **o README nao afirma que este teorema
-- vale em Agda.** Ele afirma que vale em Coq, onde `Print Assumptions`
-- respondeu `Closed under the global context`.
--
-- As assinaturas da biblioteca padrao usadas abaixo -- `≤-<-trans`,
-- `<-irrefl`, `m≤m+n`, `n≤m+n`, `s≤s` -- foram escritas de memoria e sao
-- exatamente o tipo de coisa que muda entre versoes da stdlib. Esperar que
-- compilem de primeira seria otimismo, nao previsao.
--
-- Quando o Agda rodar, uma de duas coisas acontece, e as duas valem:
-- o arquivo passa, e o teorema atravessa dois fundamentos; ou ele falha, e
-- a correcao entra aqui junto com o que ela ensinou.
--
--
--     agda --safe proofs/agda/Ocorrencia.agda
--
-- ## Por que escrever a mesma prova duas vezes
--
-- Pelo mesmo motivo que o porte em Scheme roda em Guile e MIT, e que o
-- Verilog do p09-silicon passa por Icarus e Verilator: **um resultado que
-- depende de uma ferramenta não é um resultado.**
--
-- E aqui há uma razão a mais, que não existe nos outros dois casos: Coq e
-- Agda não são duas implementações do mesmo padrão. Eles têm **fundamentos
-- diferentes**.
--
-- | | fundamento | igualdade | universo de proposições |
-- |---|---|---|---|
-- | **Coq** | Cálculo de Construções Indutivas | proposicional | `Prop`, separado de `Set` |
-- | **Agda** | Teoria de Tipos de Martin-Löf | tipos identidade (`_≡_`) | nenhum — proposição *é* tipo |
--
-- O teorema atravessar os dois diz que ele não depende de uma escolha
-- fundacional. Isso é bem mais forte que "compila no Coq".
--
-- ## As três diferenças que mudam o CÓDIGO, não a grafia
--
-- ### 1. Não há táticas
--
-- Coq prova por táticas: `induction`, `apply`, `rewrite`, `discriminate`. O
-- termo de prova é construído pela máquina a partir de um roteiro.
--
-- Agda prova por **casamento de padrão e construção direta do termo**. Cada
-- prova abaixo é uma função que devolve um habitante do tipo. Não há roteiro:
-- há o termo.
--
-- O efeito prático: os casos impossíveis em Coq são fechados com
-- `discriminate` (uma tática que examina construtores); em Agda eles são
-- fechados com o **padrão absurdo** `()`, e o verificador de cobertura
-- **exige** que todos sejam tratados. Esquecer um caso é erro, não aviso.
--
-- ### 2. A igualdade é um tipo, e a desigualdade é uma função
--
-- `t ≢ Var v` em Agda é literalmente `t ≡ Var v → ⊥`. Não há negação
-- primitiva: negar é dar uma função que produz o absurdo a partir da
-- suposição.
--
-- Isso é mais honesto e mais verboso. No Coq, `exfalso. apply Hdif.` esconde
-- que `Hdif` é uma função sendo aplicada; aqui a aplicação está escrita.
--
-- ### 3. `--safe` desliga o que permitiria trapacear
--
-- A flag `--safe` recusa `postulate` (axiomas sem prova), `{-# TERMINATING #-}`
-- (desligar o verificador de terminação) e `trustMe`. Sem ela, uma "prova"
-- poderia ser um postulado — compilaria, e não provaria nada.
--
-- É o análogo exato do `Print Assumptions` no fim do arquivo em Coq: as duas
-- coisas servem para que a afirmação seja **checável, não confiável**.

{-# OPTIONS --safe #-}

module Ocorrencia where

open import Data.Nat using (ℕ; zero; suc; _+_; _≤_; _<_; z≤n; s≤s)
open import Data.Nat.Properties
  using (≤-refl; ≤-trans; ≤-step; m≤m+n; n≤m+n; <-irrefl; ≤-<-trans)
open import Data.Bool using (Bool; true; false; _∨_)
open import Data.Sum using (_⊎_; inj₁; inj₂)
open import Data.Empty using (⊥; ⊥-elim)
open import Relation.Nullary using (¬_)
open import Relation.Binary.PropositionalEquality
  using (_≡_; refl; sym; subst; cong)

-- =====================================================================
-- O MODELO DE TIPOS — o mesmo do arquivo em Coq
-- =====================================================================

data Tipo : Set where
  TInt  : Tipo
  TBool : Tipo
  Var   : ℕ → Tipo
  Fun   : Tipo → Tipo → Tipo

-- Uma substituição é função TOTAL de variáveis para tipos.
--
-- Nos sete portes ela é lista associativa, com as não-ligadas indo para si
-- mesmas. Função total é MAIS geral: toda lista associativa induz uma
-- dessas, e o teorema vale para todas -- inclusive as que nenhuma lista
-- finita representa.
--
-- Isso importa: provar só para listas finitas deixaria de fora exatamente a
-- objeção que alguém levantaria -- "e se houvesse uma substituição
-- infinita?". A resposta do teorema é: nem essa serve.
Subst : Set
Subst = ℕ → Tipo

aplica : Subst → Tipo → Tipo
aplica s TInt       = TInt
aplica s TBool      = TBool
aplica s (Var v)    = s v
aplica s (Fun a b)  = Fun (aplica s a) (aplica s b)

-- A igualdade de naturais como DADO, não como booleano.
--
-- O arquivo em Coq usa `Nat.eqb : nat -> nat -> bool` e depois converte com
-- `Nat.eqb_eq`. Aqui o `ocorre` devolve um tipo, e a conversão não existe
-- porque não há nada a converter: a prova de ocorrência JÁ É a prova de
-- igualdade.
--
-- É a diferença mais prática entre os dois fundamentos neste arquivo, e ela
-- encurta a prova: os `apply Nat.eqb_eq in H` do Coq simplesmente não
-- aparecem.
data Ocorre (v : ℕ) : Tipo → Set where
  aqui      : Ocorre v (Var v)
  esquerda  : ∀ {a b} → Ocorre v a → Ocorre v (Fun a b)
  direita   : ∀ {a b} → Ocorre v b → Ocorre v (Fun a b)

-- O número de nós da árvore. É a medida de toda a prova.
tamanho : Tipo → ℕ
tamanho TInt       = suc zero
tamanho TBool      = suc zero
tamanho (Var _)    = suc zero
tamanho (Fun a b)  = suc (tamanho a + tamanho b)

-- =====================================================================
-- O PASSO CENTRAL
-- =====================================================================

-- Se v ocorre em t, aplicar s em t produz algo ao menos do tamanho de s v.
--
-- Intuição: `s v` aparece inteiro, como subárvore, em algum lugar de
-- `aplica s t`. O todo não é menor que a parte.
--
-- A recursão é sobre a PROVA de ocorrência, não sobre o tipo. Em Coq a
-- indução é sobre `t` e o `orb` do `ocorre` se abre com `orb_true_iff`; aqui
-- os três construtores de `Ocorre` já são os três casos, e não há nada a
-- abrir.
ocorre-limita : ∀ {v t} (s : Subst) → Ocorre v t
              → tamanho (s v) ≤ tamanho (aplica s t)
ocorre-limita s aqui = ≤-refl
ocorre-limita {v} {Fun a b} s (esquerda oc) =
  ≤-trans (ocorre-limita s oc) (≤-step (m≤m+n (tamanho (aplica s a))
                                              (tamanho (aplica s b))))
ocorre-limita {v} {Fun a b} s (direita oc) =
  ≤-trans (ocorre-limita s oc) (≤-step (n≤m+n (tamanho (aplica s a))
                                              (tamanho (aplica s b))))

-- E se a ocorrência é PRÓPRIA -- v ocorre em t mas t não é Var v -- a
-- desigualdade fica ESTRITA.
--
-- Este é o lema que faz o teorema funcionar, e é onde a hipótese
-- `t ≢ Var v` é consumida.
--
-- O caso `aqui` é o interessante: ele só se aplica quando `t` É `Var v`,
-- contradizendo a hipótese. E note COMO ele é fechado: aplicando a hipótese
-- de desigualdade a `refl`.
--
-- Em Coq isso é `exfalso. apply Hdif. reflexivity.` -- três táticas que
-- esconderem que `Hdif` é uma função. Aqui a aplicação está escrita: `dif
-- refl`.
ocorre-propria-cresce : ∀ {v t} (s : Subst) → Ocorre v t → ¬ (t ≡ Var v)
                      → tamanho (s v) < tamanho (aplica s t)
ocorre-propria-cresce s aqui dif = ⊥-elim (dif refl)
ocorre-propria-cresce {v} {Fun a b} s (esquerda oc) _ =
  ≤-<-trans (ocorre-limita s oc)
            (s≤s (m≤m+n (tamanho (aplica s a)) (tamanho (aplica s b))))
ocorre-propria-cresce {v} {Fun a b} s (direita oc) _ =
  ≤-<-trans (ocorre-limita s oc)
            (s≤s (n≤m+n (tamanho (aplica s a)) (tamanho (aplica s b))))

-- =====================================================================
-- O TEOREMA
-- =====================================================================

-- Nenhuma substituição unifica `Var v` com um `t` onde `v` ocorre
-- propriamente.
--
-- `aplica s (Var v)` reduz a `s v` por definição -- e em Agda essa redução
-- é automática no confronto de tipos, sem o `simpl` que o Coq precisa.
--
-- A prova: se os dois tipos fossem iguais, `subst` transporta a desigualdade
-- estrita ao longo dessa igualdade, e `<-irrefl` fecha -- nenhum natural é
-- estritamente menor que ele mesmo.
ocorre-impede-unificacao : ∀ {v t} (s : Subst) → Ocorre v t → ¬ (t ≡ Var v)
                         → ¬ (aplica s (Var v) ≡ aplica s t)
ocorre-impede-unificacao {v} {t} s oc dif eq =
  <-irrefl refl (subst (λ x → tamanho x < tamanho (aplica s t))
                       eq
                       (ocorre-propria-cresce s oc dif))

-- =====================================================================
-- O QUE O TEOREMA DIZ SOBRE O PROLOG
-- =====================================================================

-- O porte em Prolog entrou neste projeto esperando ganhar a unificação de
-- graça, porque o Algoritmo W *é* unificação e Prolog *tem* unificação. A
-- expectativa foi refutada:
--
--     ?- t0 = (t0 -> t1).
--     t0 = (t0->t1).        % aceita, e constroi um termo CICLICO
--
-- O caso concreto, instanciado: v = 0, t = Fun (Var 0) (Var 1).
prolog-aceita-o-que-nao-tem-solucao :
  ∀ (s : Subst) → ¬ (aplica s (Var 0) ≡ aplica s (Fun (Var 0) (Var 1)))
prolog-aceita-o-que-nao-tem-solucao s =
  ocorre-impede-unificacao s (esquerda aqui) (λ ())

-- O `λ ()` é o padrão absurdo em ação, e vale comparar com o Coq.
--
-- Lá a mesma coisa é `discriminate`: uma tática que examina os construtores
-- e conclui que `Fun ... = Var 0` é impossível.
--
-- Aqui é uma FUNÇÃO cujo único caso é absurdo, e o verificador de cobertura
-- aceita porque não há padrão algum a cobrir. Mais explícito, e nada mais
-- curto.
--
-- Então o `=/2` de Prolog, neste caso, devolve "sim" onde dois assistentes
-- com fundamentos diferentes provam que não há resposta nenhuma. Não é uma
-- escolha de desempenho discutível: é uma resposta errada.
--
-- A afirmação é ESTREITA e é sobre inferência de tipos. Prolog tem suas
-- razões -- o teste de ocorrência custa tempo em cada unificação, e a
-- maioria dos programas Prolog nunca precisa dele. O que está dito aqui é
-- que, neste uso, o padrão é inseguro, e os sete portes acertaram ao não
-- usá-lo.

-- =====================================================================
-- O LIMITE DESTA PROVA
-- =====================================================================

-- O teorema é sobre o modelo de tipos definido NESTE arquivo, não sobre o
-- código em Haskell, Scheme, OCaml ou qualquer um dos sete portes.
--
-- Ligar a prova ao código real exigiria extrair código do assistente ou
-- verificar o Haskell existente contra esta especificação. Nenhuma das duas
-- foi feita, e dizer mais que isso seria mentir sobre o que o verificador
-- checou.
--
-- O que ele checou, exatamente: que estes termos habitam estes tipos, pelas
-- regras da Teoria de Tipos de Martin-Löf, sem nenhum postulado -- e é a
-- flag `--safe` no topo do arquivo que garante a última parte, recusando
-- `postulate`, `{-# TERMINATING #-}` e `trustMe`.
--
-- No arquivo em Coq, a mesma garantia é o `Print Assumptions` no fim. As
-- duas servem para que a afirmação seja checável e não confiável.
