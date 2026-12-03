(* Ocorrencia.v — o teste de ocorrência não é precaução, é necessidade lógica.
 *
 *     coqc proofs/coq/Ocorrencia.v
 *
 * ## O que este arquivo prova
 *
 * Que se uma variável de tipo [v] ocorre PROPRIAMENTE dentro de um tipo [t],
 * então nenhuma substituição unifica [Var v] com [t]:
 *
 *     Theorem ocorre_impede_unificacao :
 *       forall v t s, ocorre v t = true -> t <> Var v ->
 *                     aplica s (Var v) <> aplica s t.
 *
 * Os sete portes do verificador da forge recusam esse programa, com uma
 * justificativa que sempre foi informal: "sem o teste de ocorrência a
 * inferência entra em laço, ou constrói um tipo cíclico".
 *
 * O teorema diz a coisa mais forte e mais exata: **não é que o algoritmo se
 * perderia — é que não existe resposta.** Recusar é a única coisa correta.
 *
 * Ver [proofs/PROVA.md] para por que ESTE teorema e não "o Algoritmo W é
 * correto" (aquele é trabalho de meses, e uma prova pela metade não prova
 * nada).
 *
 * ## A estratégia: tamanho, não terminação
 *
 * O argumento informal fala de laço infinito, e formalizar isso exigiria
 * falar de terminação — difícil e desnecessário. A prova aqui é por
 * cardinalidade:
 *
 *   1. [tamanho : tipo -> nat], o número de nós da árvore;
 *   2. se [v] ocorre em [t], então [tamanho (aplica s (Var v)) <=
 *      tamanho (aplica s t)];
 *   3. se [v] ocorre PROPRIAMENTE, a desigualdade é ESTRITA;
 *   4. nenhum natural é estritamente menor que ele mesmo.
 *
 * Finito, verificável, e não menciona laços.
 *)

Require Import Coq.Arith.Arith.
Require Import Coq.Bool.Bool.
Require Import Coq.Strings.String.
Require Import Coq.Lists.List.
Import ListNotations.

(* ===================================================================== *)
(* O MODELO DE TIPOS                                                     *)
(* ===================================================================== *)

(* O mesmo tipo dos sete portes: dois tipos base, variáveis e função.
 *
 * As variáveis são [nat] e não [string], de propósito. No verificador elas
 * são "t0", "t1", ... — ou seja, já são números com um prefixo. Usar [nat]
 * aqui dá igualdade decidível de graça ([Nat.eqb]) sem carregar a teoria de
 * strings, e não perde nada: a prova não fala do NOME da variável, só de
 * identidade. *)
Inductive tipo : Type :=
  | TInt  : tipo
  | TBool : tipo
  | Var   : nat -> tipo
  | Fun   : tipo -> tipo -> tipo.

(* Uma substituição é uma função total de variáveis para tipos.
 *
 * Nos portes ela é lista associativa, com as não-ligadas indo para si mesmas.
 * Aqui ela é função total, e isso é MAIS geral: toda lista associativa
 * induz uma dessas, e o teorema vale para todas — inclusive as que nenhuma
 * lista finita representa.
 *
 * Isso importa: provar para listas finitas deixaria de fora exatamente o
 * caso que alguém suspeitaria, que é "e se houvesse uma substituição
 * infinita?". A resposta do teorema é: nem essa serve. *)
Definition subst := nat -> tipo.

Fixpoint aplica (s : subst) (t : tipo) : tipo :=
  match t with
  | TInt     => TInt
  | TBool    => TBool
  | Var v    => s v
  | Fun a b  => Fun (aplica s a) (aplica s b)
  end.

(* O teste de ocorrência: a função que os sete portes implementam. *)
Fixpoint ocorre (v : nat) (t : tipo) : bool :=
  match t with
  | TInt     => false
  | TBool    => false
  | Var w    => Nat.eqb v w
  | Fun a b  => orb (ocorre v a) (ocorre v b)
  end.

(* O número de nós da árvore. É a medida de toda a prova. *)
Fixpoint tamanho (t : tipo) : nat :=
  match t with
  | TInt     => 1
  | TBool    => 1
  | Var _    => 1
  | Fun a b  => S (tamanho a + tamanho b)
  end.

(* Todo tipo tem ao menos um nó. Usado para que as somas não degenerem. *)
Lemma tamanho_positivo : forall t, 1 <= tamanho t.
Proof.
  induction t; simpl; try apply le_n.
  (* O caso [Fun]: [S (tamanho t1 + tamanho t2)] é ao menos 1 porque é um
     sucessor. Nenhuma hipótese é necessária. *)
  apply le_n_S. apply Nat.le_0_l.
Qed.

(* ===================================================================== *)
(* O PASSO CENTRAL                                                       *)
(* ===================================================================== *)

(* Se [v] ocorre em [t], aplicar [s] em [t] produz algo ao menos do tamanho
 * de [s v].
 *
 * Intuição: [s v] aparece inteiro, como subárvore, em algum lugar de
 * [aplica s t]. Então o todo não é menor que a parte.
 *
 * A indução é sobre [t], e o caso [Fun] é onde o [orb] do [ocorre] se abre
 * em dois: ou a variável está à esquerda, ou à direita, e nos dois casos a
 * hipótese de indução correspondente dá o resultado. *)
Lemma ocorre_limita_tamanho :
  forall v t s, ocorre v t = true -> tamanho (s v) <= tamanho (aplica s t).
Proof.
  intros v t s H.
  induction t as [| | w | a IHa b IHb]; simpl in *.
  - (* TInt: [ocorre] devolveu false, então a hipótese é [false = true]. *)
    discriminate H.
  - (* TBool: idem. *)
    discriminate H.
  - (* Var w: [ocorre v (Var w)] é [Nat.eqb v w], então [v = w], e os dois
       lados são literalmente o mesmo termo. *)
    apply Nat.eqb_eq in H. subst w. apply le_n.
  - (* Fun a b: o [orb] dá dois casos. *)
    apply orb_true_iff in H. destruct H as [Ha | Hb].
    + (* à esquerda: [tamanho (s v) <= tamanho (aplica s a)], e o pai é
         maior que o filho esquerdo. *)
      apply Nat.le_trans with (m := tamanho (aplica s a)).
      * apply IHa. exact Ha.
      * apply Nat.le_le_succ_r. apply Nat.le_add_r.
    + (* à direita: simétrico, mas a soma precisa ser comutada antes de
         [le_add_r] servir. *)
      apply Nat.le_trans with (m := tamanho (aplica s b)).
      * apply IHb. exact Hb.
      * apply Nat.le_le_succ_r.
        rewrite Nat.add_comm. apply Nat.le_add_r.
Qed.

(* E se a ocorrência é PRÓPRIA — [v] ocorre em [t] mas [t] não é [Var v] —
 * a desigualdade fica ESTRITA.
 *
 * Este é o lema que faz o teorema funcionar, e é onde a hipótese
 * [t <> Var v] é consumida.
 *
 * O caso [Var w] é o interessante: [ocorre v (Var w) = true] força [v = w],
 * o que faria [t = Var v] — contradizendo a hipótese. Então esse caso é
 * VAZIO, e é por isso que a prova pode ser estrita. *)
Lemma ocorre_propria_cresce :
  forall v t s,
    ocorre v t = true -> t <> Var v ->
    tamanho (s v) < tamanho (aplica s t).
Proof.
  intros v t s Hoc Hdif.
  destruct t as [| | w | a b]; simpl in *.
  - discriminate Hoc.
  - discriminate Hoc.
  - (* Var w: a hipótese [t <> Var v] elimina este caso. *)
    apply Nat.eqb_eq in Hoc. subst w.
    exfalso. apply Hdif. reflexivity.
  - (* Fun a b: a variável está num dos filhos, e o pai é ESTRITAMENTE maior
       que qualquer filho -- porque [Fun] acrescenta um nó. É aqui que o
       [S] da definição de [tamanho] paga. *)
    apply orb_true_iff in Hoc. destruct Hoc as [Ha | Hb].
    + apply Nat.le_lt_trans with (m := tamanho (aplica s a)).
      * apply ocorre_limita_tamanho. exact Ha.
      * apply Nat.lt_succ_r. apply Nat.le_add_r.
    + apply Nat.le_lt_trans with (m := tamanho (aplica s b)).
      * apply ocorre_limita_tamanho. exact Hb.
      * apply Nat.lt_succ_r.
        rewrite Nat.add_comm. apply Nat.le_add_r.
Qed.

(* ===================================================================== *)
(* O TEOREMA                                                             *)
(* ===================================================================== *)

(* Nenhuma substituição unifica [Var v] com um [t] onde [v] ocorre
 * propriamente.
 *
 * [aplica s (Var v)] é [s v] por definição, então o lema anterior diz que
 * [tamanho (s v) < tamanho (aplica s t)]. Se os dois tipos fossem iguais,
 * os tamanhos seriam iguais, e um natural seria estritamente menor que ele
 * mesmo. *)
Theorem ocorre_impede_unificacao :
  forall v t s,
    ocorre v t = true -> t <> Var v ->
    aplica s (Var v) <> aplica s t.
Proof.
  intros v t s Hoc Hdif Heq.
  (* [Heq : aplica s (Var v) = aplica s t], e queremos [False]. *)
  assert (Hlt : tamanho (s v) < tamanho (aplica s t))
    by (apply ocorre_propria_cresce; assumption).
  (* [aplica s (Var v)] reduz a [s v]. *)
  simpl in Heq.
  rewrite Heq in Hlt.
  (* Agora [Hlt : tamanho (aplica s t) < tamanho (aplica s t)]. *)
  apply Nat.lt_irrefl in Hlt. exact Hlt.
Qed.

(* ===================================================================== *)
(* O QUE O TEOREMA DIZ SOBRE O PROLOG                                    *)
(* ===================================================================== *)

(* O porte em Prolog entrou neste projeto esperando ganhar a unificação de
 * graça, porque o Algoritmo W *é* unificação e Prolog *tem* unificação. A
 * expectativa foi refutada:
 *
 *     ?- t0 = (t0 -> t1).
 *     t0 = (t0->t1).        % aceita, e constroi um termo CICLICO
 *
 * O caso concreto, instanciado: [v = 0], [t = Fun (Var 0) (Var 1)]. *)

Example prolog_aceita_o_que_nao_tem_solucao :
  forall s, aplica s (Var 0) <> aplica s (Fun (Var 0) (Var 1)).
Proof.
  intro s.
  apply ocorre_impede_unificacao.
  - (* [ocorre 0 (Fun (Var 0) (Var 1)) = true] -- por computação. *)
    reflexivity.
  - (* [Fun (Var 0) (Var 1) <> Var 0] -- construtores diferentes. *)
    discriminate.
Qed.

(* Então o `=/2` de Prolog, neste caso, devolve "sim" onde o teorema prova
 * que não há resposta nenhuma. Não é uma escolha de desempenho discutível:
 * é uma resposta errada.
 *
 * A afirmação é ESTREITA e é sobre inferência de tipos. Prolog tem suas
 * razões -- o teste de ocorrência custa tempo em cada unificação, e a
 * maioria dos programas Prolog nunca precisa dele. O que está dito aqui é
 * que, neste uso, o padrão é inseguro, e os sete portes acertaram ao não
 * usá-lo. *)

(* ===================================================================== *)
(* O LIMITE DESTA PROVA, DITO AQUI E NÃO SÓ NO README                    *)
(* ===================================================================== *)

(* O teorema é sobre o modelo de tipos definido NESTE arquivo, não sobre o
 * código em Haskell, Scheme, OCaml ou qualquer um dos sete portes.
 *
 * Ligar a prova ao código real exigiria uma de duas coisas:
 *
 *   * extrair código do Coq (possível -- [Extraction] -- e daria um
 *     verificador OCaml PROVADO, mas seria um oitavo porte, com outro
 *     contrato);
 *   * verificar o Haskell existente contra esta especificação (muito mais
 *     trabalho, e precisaria de uma semântica formal de Haskell).
 *
 * Nenhuma das duas foi feita. O que está provado é uma proposição sobre o
 * ALGORITMO, e dizer mais que isso seria mentir sobre o que [coqc] verificou.
 *
 * O que [coqc] verificou, exatamente: que os dois lemas e o teorema seguem
 * das definições acima pelas regras do Cálculo de Construções Indutivas, sem
 * nenhum axioma além dos do próprio Coq. A linha abaixo imprime isso, e ela
 * fica no arquivo para que a afirmação seja checável e não confiável. *)

Print Assumptions ocorre_impede_unificacao.
