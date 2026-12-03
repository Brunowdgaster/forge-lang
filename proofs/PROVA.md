# O que vai ser provado, e por que exatamente isto

Os sete portes do verificador **implementam** o Algoritmo W, e concordam byte
a byte em 23 casos. Nenhum deles **prova** nada: 23 casos é 23 casos.

Esta pasta prova um teorema sobre o algoritmo, em assistentes de prova. E a
escolha do teorema é a decisão de projeto, não a linguagem.

## O teorema

> **Se uma variável de tipo `v` ocorre propriamente dentro de um tipo `t`,
> então não existe substituição alguma que unifique `Var v` com `t`.**

"Propriamente" significa: `v` ocorre em `t`, e `t` não é `Var v` ele mesmo.

Em uma linha de Coq:

```coq
Theorem ocorre_impede_unificacao :
  forall v t s,
    ocorre v t = true -> t <> Var v ->
    aplica s (Var v) <> aplica s t.
```

## Por que este teorema, e não "o Algoritmo W é correto"

Provar correção e completude do Algoritmo W é um resultado conhecido, e a
prova formal dele é um trabalho de meses — existem desenvolvimentos
publicados com milhares de linhas. Tentá-lo aqui produziria uma prova pela
metade, e uma prova pela metade não prova nada.

Este teorema é **pequeno e verdadeiro**, e é o que sustenta a linha de código
que mais apareceu neste projeto:

```scheme
((esta? v (ftv t))
 (falha (string-append "tipo infinito: " v " ocorre em " (pretty-type t))))
```

Esse `falha` existe nos sete portes. Ele recusa o programa, e a justificativa
sempre foi informal: *"sem o teste de ocorrência a inferência entra em laço,
ou constrói um tipo cíclico"*. O teorema diz a coisa mais forte e mais exata:
**não é que o algoritmo se perderia — é que não existe resposta.** Recusar é
a única coisa correta a fazer.

## A conexão com o achado do porte em Prolog

O porte em Prolog entrou neste projeto esperando ganhar a unificação de graça,
porque o Algoritmo W *é* unificação e Prolog *tem* unificação embutida. A
expectativa foi refutada:

```prolog
?- t0 = (t0 -> t1).
t0 = (t0->t1).        % aceita, e constroi um termo CICLICO
```

O `=/2` de Prolog **não faz teste de ocorrência**, e a variante que faz —
`unify_with_occurs_check/2` — não é o padrão.

Então o teorema desta pasta prova que **o padrão de Prolog está errado para
este uso**. Não "é uma escolha de desempenho discutível": a unificação sem
teste de ocorrência produz uma resposta onde o teorema diz que não há
nenhuma.

> Prolog tem suas razões — o teste de ocorrência custa tempo em cada
> unificação, e a maioria dos programas Prolog nunca precisa dele. A
> afirmação aqui é estreita e é sobre **inferência de tipos**: neste uso, o
> padrão é inseguro, e os sete portes acertaram ao não usá-lo.

## A estratégia da prova

Por **tamanho**, e não por indução sobre a estrutura da unificação.

1. Define-se `tamanho : tipo -> nat` — o número de nós da árvore.
2. Prova-se: se `v` ocorre em `t`, então
   `tamanho (aplica s (Var v)) <= tamanho (aplica s t)`.
3. Prova-se: se `v` ocorre **propriamente**, a desigualdade é **estrita**.
4. Um número natural não é estritamente menor que ele mesmo. Fim.

A estratégia importa porque ela é **finita e verificável**, ao contrário de
um argumento sobre laços infinitos, que precisaria falar de terminação —
muito mais difícil de formalizar e completamente desnecessário aqui.

## O que esta pasta NÃO prova

* Que a implementação em Haskell está correta. O teorema é sobre o
  **algoritmo**, num modelo de tipos definido em Coq. Ligar a prova ao código
  real exigiria extrair o código do Coq ou verificar o Haskell — nenhum dos
  dois foi feito.
* Que o Algoritmo W é correto ou completo.
* Que os 23 casos de teste são suficientes. Eles não são, e é por isso que
  esta pasta existe.

O que está provado é uma proposição: **o teste de ocorrência não é uma
precaução, é uma necessidade lógica.** Nada além.

## O estado, agora

| assistente | fundamento | estado |
|---|---|---|
| **Coq** 8.20.1 | Cálculo de Construções Indutivas | ✅ **verificado, sem axiomas** — `Print Assumptions` respondeu `Closed under the global context` |
| **Agda** | Teoria de Tipos de Martin-Löf | ⬜ **escrito, NÃO verificado** — a instalação falhou duas vezes nesta máquina (404 do apt, depois falta de memória) |
| **Lean 4** | CCI com *proof irrelevance* | ⬜ não começado |

A tabela está aqui em vez de só no README porque é a primeira coisa que
alguém precisa saber ao abrir esta pasta: **uma das duas provas não passou
por compilador nenhum.**

O `proofs/verifica.sh` exige o Coq e não exige o Agda, e a CI faz o mesmo. Um
arquivo não verificado no repositório não é um problema — um arquivo não
verificado *contado como prova* seria.

## Por que em mais de um assistente

Pelo mesmo motivo que o porte em Scheme roda em Guile e MIT, e que o Verilog
do [`p09-silicon`](https://github.com/Brunowdgaster/silicon) passa por Icarus
e Verilator: **um resultado que depende de uma ferramenta não é um
resultado.**

E aqui há uma razão a mais. Coq, Agda e Lean têm fundamentos *diferentes* —
não só sintaxes diferentes:

| | fundamento | igualdade |
|---|---|---|
| **Coq** | Cálculo de Construções Indutivas | proposicional, com `Prop` separado de `Set` |
| **Agda** | Teoria de Tipos de Martin-Löf | tipos identidade, sem `Prop` |
| **Lean 4** | CCI com axioma da escolha e proof irrelevance | `Prop` é *irrelevante* |

O mesmo teorema atravessar os três diz que ele não depende de uma escolha
fundacional — o que é uma afirmação bem mais forte que "compila no Coq".
