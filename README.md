# forge-lang — uma linguagem funcional com inferência total, compilando para a VM do P01

<!-- APRESENTACAO: gerado por p12-toolbelt/lua/apresenta.lua -->

## Sobre este repositório — **P02 de 14**

### O que este projeto faz

**Uma linguagem de programação criada do zero.**

Quando você escreve um programa, algo precisa ler o texto que você digitou,
conferir se ele faz sentido e traduzi-lo para instruções que a máquina
executa. Esse "algo" é um **compilador**, e é ele que está aqui.

A linguagem criada tem uma característica incomum: você **nunca precisa dizer
se uma coisa é número ou texto** — o compilador descobre sozinho, e reclama se
você se contradisser. O que ele produz roda na máquina virtual do projeto
**P01**, sem alteração.

E o mesmo verificador foi escrito **nove vezes**, em nove linguagens, porque
*"meu compilador funciona"* só vale se outra implementação concordar.

### Por que ele existe

Este é o **projeto P02 — `forge-lang`**, o segundo de **catorze projetos** de um portfólio
cuja finalidade é demonstrar domínio do **maior número possível de
linguagens de programação** — hoje **102 linguagens distintas**, e cada
uma **verificada por execução**, não por aparecer numa lista.

São catorze projetos em **quinze repositórios**: o décimo quinto é o **índice**, que guarda o
plano, o ambiente e a contagem do conjunto — e não é um projeto.

O que isso quer dizer, concretamente: nenhuma linguagem entra na contagem
por ter um arquivo no repositório. Ela entra quando existe uma suíte que a
**roda** e compara o resultado com uma referência independente — e quando
essa suíte passa na integração contínua, numa máquina limpa. São
**121 de 132** itens feitos no conjunto.

O índice — o plano dos catorze projetos, o ambiente completo e a contagem
auditável — está em
**[poliglota](https://github.com/Brunowdgaster/poliglota)**, onde este repositório
aparece como **P02**.

### As doze linguagens deste projeto

- **Clojure**
- **Common Lisp**
- **Coq**
- **Emacs Lisp**
- **F#**
- **Haskell**
- **OCaml**
- **Prolog**
- **Racket**
- **Scheme**
- **Standard ML**
- **WebAssembly**

O plano deste projeto previa **quinze**, e **doze** estão feitas. O que falta
está nomeado no `ROADMAP.md` do índice, com o motivo — e o motivo nunca
é *"depois eu vejo"*: é hardware que não existe aqui, conta paga, ou
permissão que o ambiente nega.

### As ferramentas usadas, e por quê

Uma linguagem funcional com inferência de tipos, e **nove verificadores
independentes** do mesmo algoritmo — porque "meu type-checker funciona" só
vale se outra implementação concordar. Do `apt`: `ghc` (Haskell), `ocaml`,
`swi-prolog`, `sbcl` (Common Lisp), `clojure`, `racket`, `emacs-nox` (Emacs
Lisp) e o `wabt`, que monta o *backend* WebAssembly. O `.NET` entra pela ação
oficial, para o verificador em F#.

O `wabt` merece nota: ele estava instalado no **trabalho errado** da CI, e por
isso o *backend* WebAssembly **nunca era verificado** — enquanto o log exibia
`wat2wasm --version` e fazia a cobertura *parecer* existir. Corrigido, com
`FORGE_EXIGE=1` para que ausência de ferramenta passe a ser falha.

Toda ferramenta instalada para este portfólio está registrada no
**[AMBIENTE.md](https://github.com/Brunowdgaster/poliglota/blob/main/AMBIENTE.md)**
do índice — com versão, tamanho em disco, **o comando que a desinstala**
e o motivo de ela existir. **Nada foi pago**: a regra declarada do
portfólio é usar apenas o que é gratuito e sem cadastro.

### Como foi desenvolvido

Nove implementações do mesmo verificador, em nove famílias de linguagem
diferentes, conferidas contra o mesmo corpus de programas — os que devem
passar e os que devem ser **rejeitados**, com a mensagem certa.

A lição mais cara deste repositório foi sobre o próprio placar: ele dizia
*"suite completa (39 verificacoes)"* quando já eram **57**. Um rótulo escrito
à mão não acompanha o código, então hoje o número é **contado** e há guarda
que falha se o rótulo e a contagem divergirem.

O método é o mesmo nos catorze repositórios: **a afirmação
vem sempre com o comando que a verifica**. Quando uma ferramenta falta, a
suíte diz `pulado` em vez de passar em silêncio — e a variável de
ambiente **`P02_EXIGE=1`** transforma pulo em falha, que é o modo que a
integração contínua usa. *Verde porque a ferramenta faltou* não é verde.

<!-- FIM APRESENTACAO -->

Compilador completo em Haskell: léxico, sintaxe, **inferência de tipos de
Hindley-Milner** e geração de bytecode. O que sai daqui roda nas duas
implementações independentes da VM do projeto
[metal-vm](https://github.com/Brunowdgaster/metal-vm), sem modificação nenhuma
nelas.

Projeto 02 de 14 de um portfólio poliglota — índice em
[Brunowdgaster/poliglota](https://github.com/Brunowdgaster/poliglota).

```
$ cat examples/fib.fg
let rec fib n =
  if n < 2 then n
  else fib (n - 1) + fib (n - 2)

let main = print (fib 20)

$ forge types examples/fib.fg          # nenhum tipo foi anotado no fonte
fib : Int -> Int
main : Int

$ forge build examples/fib.fg -o fib.fbc
forge: 104 bytes -> fib.fbc

$ fvm exec fib.fbc                      # a VM em C do P01
6765
$ fvm-rust exec fib.fbc                 # a VM em Rust do P01
6765
```

> **Status:** front-end **completo** (inferência total) e back-end **completo
> para ordem superior** — a Fase 2 foi implementada: closures, captura de
> variável livre, composição e aplicação parcial compilam e rodam. Custou
> **uma** instrução nova na VM do P01. Falta apenas `let rec` local.
> **Além do Haskell:** sete portes do verificador (OCaml, F#, Standard ML, Prolog, Racket, Common Lisp, Scheme), a prova em Coq, e um **segundo backend em WebAssembly (WAT)** — ver [Estado atual](#estado-atual).
>
> Seguem **bloqueadas** por motivo externo, e não por falta de trabalho: Lean 4, TLA+ e PL/I (negados pelo classificador do ambiente), Agda (precisa de pedido explícito), Idris e Isabelle (sem pacote `apt`).
>
> *Este bloco estava desatualizado: ele afirmava que OCaml, F#, os Lisps, Prolog e Coq "ainda não começaram" muito depois de todos estarem no repositório e na CI. Um rótulo que ninguém verifica apodrece, e este apodreceu.*

## Objetivo do projeto

Um compilador é o lugar onde teoria de tipos deixa de ser slide e passa a ter
que funcionar. O P02 existe para responder três coisas **escrevendo**, não
lendo:

| pergunta | como o projeto responde |
|---|---|
| Inferência de Hindley-Milner funciona mesmo sem nenhuma anotação? | O fonte da linguagem **não tem sintaxe** para anotar tipo. Se a inferência falhar, não há escapatória |
| O verificador de tipos é independente do gerador de código? | Testes em `tests/phase2/` exigem que o verificador **aceite** e o backend **recuse** o mesmo programa |
| O bytecode do P01 serve de alvo real, ou só de demonstração? | 8 programas compilados aqui rodam nas duas VMs do P01, e os bytes batem com o montador em C dele |

A terceira é a que amarra o portfólio: o P01 afirmou que o bytecode foi
"desenhado para o P02 estender". Este projeto é a verificação dessa afirmação —
e ela se sustentou, com uma limitação identificada e dimensionada.

## Resultado

**39 verificações, todas passando** nas três configurações de VM do P01
(`switch`, computed goto e Rust), em quatro categorias:

| categoria | o que verifica | n |
|---|---|---|
| `tests/ok/` | compila, roda na VM do P01, saída confere | 16 |
| `tests/err/` | o **verificador de tipos** recusa, com a mensagem certa | 6 |
| `tests/phase2/` | o verificador **aceita** e o backend recusa, com motivo | 1 |
| bytes | o `.fbc` do forge é **idêntico** ao do montador em C do P01 | 16 |

### Ordem superior funciona, e custou uma instrução

A Fase 2 testou a afirmação central do portfólio: o P01 dizia que o bytecode
foi "desenhado para o P02 estender". Quando o forge precisou de closures,
quanto da VM precisou mudar?

**Uma instrução.** `CALLI nargs` — chamada indireta, em que o destino vem dos
dados. Closure é um array comum `[endereço, capturados...]`, então o heap e o
coletor do P01 bastaram; `PUSH` passou a aceitar rótulo, o que dispensou um
segundo opcode. Alocar a closure é `NEWARR` + `ASET`, que já existiam.

O que compila agora:

```forge
let compose f g = \x -> f (g x)     -- lambda capturando duas funcoes
let dobra x = x * 2
let mais1 x = x + 1
let main =
  let h = compose dobra mais1 in
  print (h 20)                       -- 42
```

```forge
let soma3 a b c = a + b + c
let main =
  let p = soma3 1 in                 -- aplicacao parcial
  let q = p 2 in                     -- e de novo
  print (q 39)                       -- 42
```

```forge
let aplica f x = f x
let main = aplica print 42           -- builtin como valor
```

O código gerado para uma captura, com `forge emit`:

```
soma_com:              ; soma_com a = \x -> x + a
  PUSH 2
  NEWARR               ; array de 2: [endereco, capturado]
  DUP ; PUSH 0 ; PUSH $lam0 ; ASET
  DUP ; PUSH 1 ; LOAD 0     ; ASET   ; captura 'a'
  RET
main:
  PUSH 10
  CALL soma_com 1      ; chamada DIRETA: aridade exata, sem alocar closure
  LOAD 0
  PUSH 32
  CALLI 1              ; chamada INDIRETA: o destino sai da closure
  DUP ; PRINT
  STORE 0
  HALT
$lam0:                 ; (closure = slot 0, x = slot 1)
  LOAD 1
  LOAD 0 ; PUSH 1 ; AGET    ; le a captura de dentro da closure
  ADD
  RET
```

Note o `CALL soma_com 1` ao lado do `CALLI 1`: chamada direta a função de topo
com aridade exata **não** paga closure. O caminho genérico é currificado —
um argumento por vez — e é o que torna ordem superior, aplicação parcial e
sobre-aplicação o mesmo mecanismo em vez de três.

### Closures são coletadas como qualquer objeto

A VM não tem tipo de closure: tem array. Logo o mark & sweep já as percorre, e
uma closure que capture a si mesma seria coletada sem tratamento extra. O teste
`closure_gc.fg` aloca 5.000 closures descartadas e força uma coleta com a
closure útil ainda alcançável:

```
coletas de GC   : 2
bytes liberados : 320000
pico de heap    : 262144 bytes
42                        <- a closure alcancavel sobreviveu
```

### A inferência funciona, e a prova é o que ela deduz sozinha

```
$ forge types tests/ok/polimorfismo.fg
id : forall t0. t0 -> t0

$ forge types tests/ok/composicao.fg
compose : forall t2 t3 t4. (t3 -> t4) -> (t2 -> t3) -> t2 -> t4
dobra : Int -> Int
mais1 : Int -> Int
main : Int
```

A primeira linha é o tipo de `compose`, deduzido sem nenhuma anotação — e hoje
esse programa **compila e roda**, o que antes da Fase 2 não acontecia.

A categoria `tests/phase2/` continua existindo com a limitação que resta
(`let rec` local): ela exige que o verificador **aceite** e o backend
**recuse**, o que mantém verificada a afirmação de que o limite está no
backend e não no sistema de tipos.

O teste `polimorfismo.fg` usa `id` em `Int` e em `Bool` no mesmo programa,
compila e roda. Sem polimorfismo do `let`, não compilaria.

### O que o verificador recusa

Todas estas falham no `forge check`, com mensagem específica:

| programa | erro |
|---|---|
| `1 + true` | não consegui unificar Int com Bool |
| `let bad x = x x` | **tipo infinito**: t0 ocorre em t0 -> t1 (teste de ocorrência) |
| `if true then 1 else false` | ramos de tipos diferentes |
| `if 1 then 2 else 3` | condição não é Bool |
| `naoExiste 1` | variável não definida |
| programa sem `main` | boa-formação do programa |

### Os bytes batem com o P01

Para cada programa de `tests/ok/`, a suíte faz duas montagens independentes —
o `forge build` direto para `.fbc`, e o `forge emit` gerando `.fasm` que é
montado pelo **montador em C do P01** — e compara byte a byte. 8/8 idênticos.

É o teste que impede o gerador de código de divergir silenciosamente do formato
do bytecode. Divergência aqui não daria erro: daria programa que roda e produz
resultado errado.

## Como rodar

Requer GHC (≥ 9.4) e o P01 compilado ao lado.

```bash
bash build.sh                       # compila o forge com ghc, sem cabal
./build/forge version

# precisa do P01 para os testes de ponta a ponta
bash tests/run_tests.sh             # 39 verificações
bash tests/run_tests.sh build/forge ../p01-metal-vm/build-switch/fvm

# Os dois portes do verificador. Cada um precisa so da sua toolchain, e
# verifica.sh falha alto no que nao estiver compilado em vez de pular.
cd ports/ocaml  && ocamlopt -o forge_check forge_check.ml && cd ../..
cd ports/fsharp && dotnet build -c Release && cd ../..

bash ports/verifica.sh         # 23 casos x 2 portes, byte a byte
bash ports/verifica.sh ocaml   # so esse
```

O compilador **não tem dependências externas** — só `base`, `containers` e
`mtl`, que acompanham o GHC. Por isso `build.sh` é um único comando `ghc`, sem
resolução de pacotes e sem rede. Há um `hs/forge.cabal` para quem preferir
cabal, mas ele é opcional.

Comandos:

```
forge check <prog.fg>                verifica tipos
forge types <prog.fg>                tipo inferido de cada declaração
forge build <prog.fg> -o <prog.fbc>  compila para bytecode do P01
forge emit  <prog.fg>                imprime o .fasm equivalente
forge ast   <prog.fg>                imprime a árvore sintática
```

## Arquitetura

```
  prog.fg
     │
     ▼
  ┌──────────┐   [Token]    ┌──────────┐    Program    ┌──────────────┐
  │  Lexer   │─────────────▶│  Parser  │──────────────▶│    Infer     │
  │ à mão    │  com linha   │ descida  │   AST com     │  Algoritmo W │
  │          │  e coluna    │recursiva │   aridade     │              │
  └──────────┘              └──────────┘   preservada  └──────┬───────┘
                                                              │ TypeEnv
                            aceita a linguagem INTEIRA ───────┤
                                                              ▼
                            ┌──────────┐              ┌──────────────┐
                            │ Bytecode │◀─────────────│   Codegen    │
                            │ montador │   [Instr]    │ 1ª ordem só  │
                            │ 2 passes │              │              │
                            └────┬─────┘              └──────────────┘
                                 │
                   ┌─────────────┴─────────────┐
                   ▼                           ▼
              prog.fbc                    prog.fasm
          (executa na VM do P01)   (montável pelo montador do P01)
```

Quatro decisões estruturais:

1. **A aridade das funções de topo é preservada na AST.** `Decl` guarda os
   parâmetros separados do corpo em vez de currificar em `ELam` aninhada,
   porque o gerador precisa saber a aridade para emitir `CALL rotulo nargs`.
   Currificar e depois tentar recuperar a aridade é trabalho inútil. Já um
   `let` **local** é currificado, pois nunca é alvo de `CALL` direto.
2. **O verificador é independente do backend.** `forge check` aceita ordem
   superior; `forge build` recusa. A fronteira é explícita e testada.
3. **Locais são slots da pilha de operandos**, acima dos argumentos — mesma
   decisão do P01, e aqui ela faz o `let` compilar para três instruções.
4. **Duas saídas do mesmo `[Instr]`**: binário e texto. A saída de texto é o
   que permite o teste de identidade de bytes com o montador do P01.

Referência da linguagem: [docs/LANGUAGE.md](docs/LANGUAGE.md).
Desenho das closures: [docs/PHASE2.md](docs/PHASE2.md).

## Sete portes do verificador: OCaml, F#, Standard ML, Prolog, Racket, Common Lisp e Scheme

O mesmo Algoritmo W em **três linguagens da mesma família**, com saída **byte a
byte idêntica** nos 23 casos de `tests/`.

```
bash ports/verifica.sh     # 23 casos × 2 portes contra a referência
```

Haskell, OCaml e F# são as linguagens *em que compiladores são escritos*, e
implementar o mesmo verificador nas três é um dos exercícios mais reveladores
que existem — era o que o plano do projeto dizia, e o resultado confirma.

### O contrato é mais severo do que "aceita ou recusa"

`forge types` imprime o tipo inferido com **os nomes das variáveis de tipo**:

```
compose : forall t2 t3 t4. (t3 -> t4) -> (t2 -> t3) -> t2 -> t4
```

Casar isso obriga o porte a gerar variáveis frescas na **mesma ordem** que a
referência, o que só acontece percorrendo a árvore na mesma ordem em cada regra
do algoritmo. **Um porte que inferisse os tipos certos com numeração diferente
falha.** E os seis casos de erro exigem a mensagem idêntica, inclusive o número
da variável:

```
forge: erro de tipo: em 'bad': tipo infinito: t0 ocorre em t0 -> t1
```

É o análogo, aqui, da exigência de `.fbc` byte-idêntico nos portes do P01.

### Os três detalhes que decidiram o casamento

Nenhum é óbvio, e cada um produziria tipos *corretos* com saída *diferente*:

1. **o contador de variáveis frescas é global ao programa** — `inferProgram`
   roda **um** `runInfer` para todas as declarações, então a numeração continua
   de uma para a outra;
2. **`generalize` ordena lexicograficamente**, porque `Data.Set.toList` usa
   `Ord String` — então **`t10` vem antes de `t2`**. Um porte que ordenasse
   numericamente divergiria em qualquer programa com mais de dez variáveis;
3. **`composeSubst` tem união enviesada à esquerda** — as chaves vindas de `s2`
   ganham. Em F#, união de mapas não existe na biblioteca, e o enviesamento
   virou código explícito em vez de convenção.

### A tabela comparativa

Linhas do **frontend apenas**, sem comentários. `forge types` num programa
pequeno, melhor de 9, **no sistema de arquivos nativo do Linux**:

| impl | linhas | `types` | dispersão | executável |
|---|---|---|---|---|
| **Haskell** (referência) | 533 | 8 ms | 25% | 2,9 MB |
| **OCaml** | 604 | **7 ms** | 71% | **1,6 MB** |
| **F#** (ReadyToRun) | **496** | 66 ms | 183% | 84 MB |
| **F#** (framework) | — | 118 ms | 128% | — |

**O F# escreveu em menos linhas que o Haskell** — 496 contra 533 — e é o mais
lento a partir, por 8x a 17x. A causa não é o algoritmo: é inicialização do
runtime .NET mais JIT, e `ReadyToRun` corta quase metade sem fechar a
diferença.

Isso importa **para este uso**: um compilador de linha de comando paga a
partida em cada arquivo. Num processo longo, o custo é pago uma vez.

**Haskell e OCaml são indistinguíveis** aqui: 8 contra 7 ms com dispersão de
25% e 71%. Dizer que um é mais rápido seria invenção.

### O F# deixa a exaustividade passar como aviso

O achado que mais importa dos dois portes: **casamento de padrões não
exaustivo é aviso em F# (FS0025), não erro.** Sem
`<TreatWarningsAsErrors>true</TreatWarningsAsErrors>` no `.fsproj`, um caso
faltando compila e explode em execução — exatamente o que o sistema de tipos
deveria impedir. Em OCaml, o mesmo descuido é erro de compilação por padrão.

Num verificador de tipos, onde cada construção da linguagem é um caso de
`match`, essa diferença é a distância entre "o compilador me protege" e "o
compilador me avisa se eu estiver lendo".

### A armadilha que quase me fez publicar o contrário

A primeira medição deu **ReadyToRun mais lento** que o framework-dependent:
366 ms contra 246 ms, contradizendo o propósito dele.

A causa não era o .NET: era **onde os arquivos estavam.** Este repositório fica
em `/mnt/c`, o sistema de arquivos do Windows visto pelo WSL2, lento para abrir
muitos arquivos pequenos — e o build autocontido tem 84 MB em centenas de DLLs.

Copiando os **mesmos binários** para o sistema de arquivos nativo:

| | `/mnt/c` | `/root` | fator |
|---|---|---|---|
| F# ReadyToRun | 366 ms | **66 ms** | **5,5x** |
| F# framework | 246 ms | 119 ms | 2,1x |
| OCaml (controle) | 23 ms | 15 ms | 1,5x |

O controle com o OCaml é o que prova a causa: ele também melhorou, mas só 1,5x,
porque é **um** arquivo de 1,6 MB. O confundidor não foi carga de CPU, foi
**sistema de arquivos** — variável que o resto do portfólio não tinha
encontrado, e por isso a tabela declara onde foi medida.

### O sétimo porte: Scheme, e o custo que eu atribuí à coisa errada

O porte em Scheme existia para medir, numa terceira linguagem, o mesmo custo
que o par Racket/Common Lisp já tinha medido: **quanto custa não ter
casamento de padrão**. A resposta lá foi **18 linhas, 4,5 %**.

A medição em Scheme deu **+152 linhas, +38 %** — oito vezes maior. E ao
decompor o número, a causa não era o `match`:

| de onde vêm as 152 linhas | Racket | Scheme | diferença |
|---|---|---|---|
| os treze registros | 15 (`struct`) | **71** (`define-record-type`) | **+56** |
| as dez funções de lista | 4 (`require`) | **53** (escritas à mão) | **+49** |
| o resto (`cond` em vez de `match`, aninhamento de `let-values`) | — | — | ~+47 |

**105 das 152 linhas — 69 % — são biblioteca padrão, não expressividade.**

* `filter`, `sort`, `remove-duplicates` e `string-join` **não estão no R7RS
  small**. Guile e Chez têm as quatro, com assinaturas incompatíveis
  (`(sort lista <)` contra `(sort < lista)`), então usar a da implementação
  amarraria o arquivo a um Scheme. As dez estão escritas no porte.
* `define-record-type` **obriga a nomear** o construtor, o predicado e cada
  acessor; `struct` do Racket os deriva. São quatro linhas contra uma, treze
  vezes.

O custo real de não ter `match` é os ~47 restantes — **12 %**, três vezes o
que o Common Lisp pagou, e ainda assim a parte menor do total.

> A conclusão que eu ia escrever era "Scheme é 38 % mais verboso porque não
> tem casamento de padrão". Ela está errada, e foi a decomposição que a
> derrubou: **Scheme é mais verboso porque a biblioteca padrão é menor.**
> São duas afirmações diferentes sobre a mesma linguagem, e só uma é
> sustentada pelos números.

### Um efeito colateral que a contagem de linhas esconde

O porte em Racket teve um defeito que custou a primeira execução: as structs
`var` e `app` colidiram com **formas de padrão do `racket/match`**, e o
sombreamento transformou um teste de tipo num curinga silencioso.

**Em Scheme essa colisão não pode acontecer.** Cada nome — construtor,
predicado, acessor — é escrito à mão, e uma colisão seria uma redefinição
visível no arquivo. As 56 linhas extras de registro compram isso.

### O erro viaja numa continuação, não numa exceção

R7RS tem `guard` e `raise`, que dariam o equivalente ao `with-handlers` do
Racket. O porte usa `call-with-current-continuation`, por duas razões de peso
muito diferente:

1. é o mecanismo que Scheme tem desde 1975, não depende de biblioteca nem de
   modo de compatibilidade, e exibi-lo é parte do que o porte mostra;
2. o Guile escreve no **stderr** quando o programa usa um nome de
   `(scheme base)` que sombreia o núcleo:

   ```
   WARNING: (guile-user): imported module (scheme base)
            overrides core binding `raise'
   ```

   E este projeto compara stderr **byte a byte** nos seis casos de erro. O
   aviso quebraria a comparação por um motivo que nada tem a ver com tipos.

A segunda razão explica também por que `esta?` e `busca` estão escritos à mão
em vez de `member` e `assoc`, e por que `exit` chega renomeado:

```scheme
(import (rename (scheme process-context) (exit sair)))
```

`rename` é sintaxe R7RS padrão, não truque de Guile: com ela o nome `exit`
nunca é ligado, não há sombreamento, e não há aviso.

### A segunda implementação, que custou duas tentativas e pagou as duas

A intenção era que o mesmo arquivo rodasse em dois Schemes independentes — a
mesma prova que o `p09-silicon` obtém rodando o mesmo Verilog em Icarus e
Verilator. **Funciona**, e o caminho até lá vale mais que o resultado.

#### O Chez Scheme não serve, e o motivo não é o código

```
$ chezscheme --program forge-check.scm types tests/ok/arit.fg
Exception: library (scheme base) not found
```

O Chez 10 implementa **R6RS** — `(import (rnrs))` funciona, medido — e não
traz as bibliotecas do R7RS. Não é o programa usando algo fora do padrão: é a
implementação não oferecendo o padrão, e nenhuma linha do porte muda isso.

Eu havia escrito no cabeçalho que as funções à mão faziam o arquivo "deixar de
depender de qual Scheme o roda". Era falso, e está corrigido: elas removem a
dependência de **assinatura**, que é real e diferente.

#### O MIT Scheme serve, e encontrou um defeito que o Guile escondia

```
$ mit-scheme --quiet --load forge-check.scm -- types composicao.fg
;Unbound variable: char-whitespace?
```

`char-whitespace?`, `char-alphabetic?` e `char-numeric?` estão em
**`(scheme char)`**, não em `(scheme base)`. O meu import estava errado pelo
padrão — e o Guile rodou os 23 casos sem reclamar, porque oferece os
predicados de qualquer forma.

**Uma implementação permissiva não é mais conveniente: ela esconde o defeito
até o dia em que alguém roda o arquivo em outro lugar.** O Guile deu 23/23
sobre um import inválido; o MIT recusou na primeira linha que usava um deles.

#### E a incompatibilidade que sobrou está na função que o padrão define

`(command-line)` é do R7RS, e as duas devolvem coisas diferentes:

```
Guile:  ("forge-check.scm" "types" "arit.fg")
MIT:    ("mit-scheme" "--quiet" "--load" "forge-check.scm" "--"
         "types" "arit.fg")
```

As duas estão **dentro do padrão**: o R7RS diz que `command-line` devolve "a
linha de comando passada ao processo" e deixa o conteúdo por conta da
implementação.

O irônico: das onze funções que este porte escreve à mão para não depender da
implementação, nenhuma era `command-line`. A incompatibilidade que sobrou está
justamente na que o padrão define e que eu assumi portável. O contorno é uma
varredura pelo primeiro verbo conhecido, e o limite dela está escrito no
arquivo.

#### O resultado

```
Guile 3.0.11      == referência (Haskell): IDENTICO
MIT/GNU Scheme 12 == referência (Haskell): IDENTICO
```

Inclusive o `forall t2 t3 t4. (t3 -> t4) -> (t2 -> t3) -> t2 -> t4`, que
exige gerar as variáveis frescas na mesma ordem que o Haskell.

### O limite de verificar por equivalência

Os portes não geram código, então nada aqui verifica que a inferência produziu
tipos *úteis* — só que produziu os **mesmos** da referência. **Se a referência
estiver errada, os portes concordam com o erro.**

É a limitação estrutural de verificar contra outra implementação em vez de
contra uma especificação, e é o que as provas formais do roadmap (Lean, Coq,
Agda, Idris) existem para resolver: elas verificam o algoritmo contra o
**teorema**.

`ports/README.md` tem o ensaio completo.

## WebAssembly (WAT): um segundo backend, e por que ele se liga à AST

O compilador já emitia bytecode para a VM do `p01-metal-vm`. Agora emite
também **WebAssembly em texto**, e o mesmo `.fg` dá o mesmo número nos dois
caminhos:

```
$ forge wat examples/fib.fg > fib.wat
$ wat2wasm fib.wat -o fib.wasm
$ node tools/roda_wasm.mjs fib.wasm
6765
$ fvm exec fib.fbc
6765
```

### A decisão de projeto: AST, e não bytecode

Essa é a parte que vale, e ela **não é a via mais fácil** — é a única que
funciona.

O bytecode do P01 é uma máquina de pilha. O WebAssembly também é. A tentação é
traduzir instrução por instrução: `IPush` → `i64.const`, `IAdd` → `i64.add`. E
por um tempo isso funciona.

**Até chegar em `IJmp` e `IJz`.**

O WebAssembly **não tem salto arbitrário**. Não existe `goto`. Só existem
`block`, `loop`, `if` e `br`/`br_if`, que saltam para o fim de um bloco que
*envolve* o salto. É restrição deliberada da especificação: garante que todo
módulo tenha fluxo de controle **redutível**, o que permite validar e compilar
em uma passada.

Então traduzir o bytecode exigiria **reconstruir** a estrutura de controle que
a geração de bytecode acabou de **destruir** — o problema que os compiladores
para WASM chamam de *relooper* ou *stackifier*, e que é um algoritmo de
verdade.

A AST ainda **tem** essa estrutura: `EIf` é um `if`, e a recursão é `call`.

> Ligar o backend aqui não evita o trabalho difícil por preguiça — evita
> **desfazer trabalho que não precisava ter sido feito**.

### As duas metades, e a segunda vale o mesmo

| | |
|---|---|
| **8 programas** de primeira ordem | saída **idêntica** à da VM |
| **8 programas** de ordem superior | **recusados**, citando o motivo |

```
ok   wat/cobertura   8 programas iguais a VM, 8 recusados por projeto
```

A segunda metade é o que impede a afirmação de inflar. O backend não suporta
*closure*, e a suíte **exige** que cada recusa cite um motivo **concreto** —
`closure`, `SATURADA`, `chamada indireta`, `let rec`. Uma recusa genérica
passaria no teste sem dizer nada a quem lê, e esconderia uma recusa por *bug*
atrás de uma recusa por projeto.

É a mesma convenção que o projeto já usa em `tests/phase2`: **uma limitação que
ninguém testa é uma limitação que se torna defeito silencioso** no dia em que o
código mudar.

As quatro recusas são distintas, e isso importa:

| programa | motivo |
|---|---|
| `captura`, `composicao`, `closure_gc` | lambda |
| `curry`, `parcial` | aplicação **não saturada** |
| `ordem_superior`, `print_valor` | chamar um **local** (indireta) |
| `lambda` | aplicar uma **expressão** |

### Dois runtimes sobre o mesmo `.wasm`

Mesma disciplina do `p09-silicon` com Icarus e Verilator: se dois mecanismos
independentes concordam, o resultado não depende de um deles.

```
ok   wat/dois-runtimes   node == wasm-interp (padrao de bits), nos 8 modulos
```

**E a comparação é por padrão de bits, não por texto** — porque o
`wasm-interp` imprime `i64` **sem sinal**. O `-7` do `arit.fg` sai como
`18446744073709551609`.

Comparar o texto cru acusaria divergência em **todo número negativo**, e a
divergência estaria no **impressor**, não no programa. Foi exatamente o que
aconteceu na primeira tentativa, e o relatório parecia um defeito do backend.

### Duas não-equivalências, declaradas em vez de descobertas

- **`gc` é identidade aqui.** `gc n` força uma coleta na VM do P01 e devolve
  `n`. Este backend não aloca no heap — o subconjunto de primeira ordem não tem
  *closure* para alocar — então não há o que coletar. Um `gc` que
  silenciosamente não faz nada seria exatamente o tipo de equivalência falsa
  que este projeto existe para evitar.
- **`i64.div_s` e `i64.rem_s` travam** (*trap*) em divisão por zero, enquanto a
  VM do P01 tem comportamento próprio. Nenhum programa da suíte divide por
  zero, e por isso a diferença **não aparece** — está registrada no
  `hs/src/Wat.hs` para não ser descoberta depois.

### E um defeito meu, pego antes de compilar

As comparações no WASM devolvem `i32`, e a forge trabalha com `i64` em tudo —
então cada uma precisa de `i64.extend_i32_u`, o que significa **dois**
parênteses de fechamento, não um.

A primeira versão do `watOp` devolvia só o nome da instrução, e `EBin` fechava
um parêntese. **Todo programa com comparação sairia desbalanceado** — isto é,
todo programa com `if`.

Peguei lendo o próprio código antes de compilar. O `wat2wasm` também teria
pegado, mas o sintoma seria um erro de parêntese numa linha gerada, e não a
causa.

## A prova formal: o teste de ocorrência é necessidade lógica, não precaução

Os sete portes **implementam** o Algoritmo W e concordam byte a byte em 23
casos. Nenhum deles **prova** nada: 23 casos é 23 casos.

[`proofs/coq/Ocorrencia.v`](proofs/coq/Ocorrencia.v) prova, em Coq:

```coq
Theorem ocorre_impede_unificacao :
  forall v t s, ocorre v t = true -> t <> Var v ->
                aplica s (Var v) <> aplica s t.
```

> Se uma variável de tipo `v` ocorre **propriamente** dentro de um tipo `t`,
> então **não existe substituição alguma** que unifique `Var v` com `t`.

### O que isso muda em relação ao que o código já dizia

Os sete portes todos têm esta linha, com pequenas variações de sintaxe:

```scheme
((esta? v (ftv t))
 (falha (string-append "tipo infinito: " v " ocorre em " (pretty-type t))))
```

A justificativa sempre foi informal: *"sem o teste de ocorrência a inferência
entra em laço, ou constrói um tipo cíclico"*. O teorema diz a coisa mais
exata e mais forte: **não é que o algoritmo se perderia — é que não existe
resposta.** Recusar é a única coisa correta a fazer.

### Compilar não é provar

Este é o ponto que o [`proofs/verifica.sh`](proofs/verifica.sh) existe para
garantir.

Um arquivo de Coq compila com `Admitted` no lugar de `Qed` — e `Admitted`
**aceita o enunciado sem prova nenhuma**, com um aviso que ninguém lê. Então
"a prova compilou" é uma afirmação sobre sintaxe, não sobre verdade.

O script exige que `Print Assumptions` responda com a lista de axiomas
**vazia**, e falha se não responder:

```
=== Coq — Cálculo de Construções Indutivas ===
  The Coq Proof Assistant, version 8.20.1
  OK     compilou
  OK     Print Assumptions: fechada sob o contexto global (NENHUM axioma)
```

Sem axiomas — nem os opcionais do próprio Coq.

### Duas decisões de escopo, ditas antes de alguém perguntar

**Não tentei provar correção e completude do Algoritmo W.** Isso é um
resultado conhecido cuja formalização é trabalho de meses e milhares de
linhas. Tentá-lo aqui produziria uma prova pela metade, e uma prova pela
metade não prova nada. Este teorema é **pequeno e verdadeiro**.

**A substituição é função total, não lista associativa.** Nos portes ela é
lista, com as variáveis não ligadas indo para si mesmas. Função total é
**mais geral**: toda lista induz uma dessas, e o teorema vale também para as
que nenhuma lista finita representa — que é exatamente a objeção que alguém
levantaria (*"e se houvesse uma substituição infinita?"*). Nem essa serve.

### O corolário sobre o Prolog

O porte em Prolog entrou neste projeto esperando ganhar a unificação de
graça, e a expectativa foi refutada: o `=/2` **não faz teste de ocorrência**.

```prolog
?- t0 = (t0 -> t1).
t0 = (t0->t1).        % aceita, e constroi um termo CICLICO
```

O caso está instanciado e provado no arquivo:

```coq
Example prolog_aceita_o_que_nao_tem_solucao :
  forall s, aplica s (Var 0) <> aplica s (Fun (Var 0) (Var 1)).
```

Então o `=/2` padrão devolve **"sim"** onde o Coq prova que não há resposta
nenhuma. Não é uma escolha de desempenho discutível: para este uso é uma
**resposta errada**, e os sete portes acertaram ao não usá-lo.

A afirmação é **estreita**. Prolog tem suas razões — o teste custa tempo em
cada unificação, e a maioria dos programas Prolog nunca precisa dele. O que
está dito é que, em **inferência de tipos**, o padrão é inseguro.

### O estado, e o que ainda não foi verificado

| assistente | fundamento | estado |
|---|---|---|
| **Coq** 8.20.1 | Cálculo de Construções Indutivas | ✅ **verificado, sem axiomas** |
| **Agda** | Teoria de Tipos de Martin-Löf | ⬜ **escrito, NÃO verificado** |
| **Lean 4** | CCI com *proof irrelevance* | ⬜ não começado |

[`proofs/agda/Ocorrencia.agda`](proofs/agda/Ocorrencia.agda) está escrito e
**não passou por compilador nenhum** — a instalação do Agda falhou duas vezes
nesta máquina (um 404 do apt num `.deb` de dependência, depois o sistema
matou o processo por falta de memória). O aviso está no topo do próprio
arquivo, e a CI **exige o Coq e não exige o Agda**.

Um arquivo não verificado no repositório não é problema. Um arquivo não
verificado **contado como prova** seria.

A razão de querer o segundo não é redundância: Coq e Agda têm **fundamentos
diferentes** — `Prop` separado de `Set` contra proposição-é-tipo. O mesmo
teorema atravessar os dois diria que ele não depende de uma escolha
fundacional, o que é bem mais forte que "compila no Coq".

### E o limite desta prova

O teorema é sobre o **modelo de tipos definido nos arquivos de prova**, não
sobre o código em Haskell nem em nenhum dos sete portes. Ligar os dois
exigiria extrair código do Coq (daria um oitavo porte, provado, com outro
contrato) ou verificar o Haskell contra esta especificação (precisaria de uma
semântica formal de Haskell). Nenhuma das duas foi feita.

O detalhe de por que este teorema e não outro está em
[`proofs/PROVA.md`](proofs/PROVA.md).

## Linguagens e ferramentas

| Ferramenta | Onde é usada | Por que ela, e não outra | Alternativa descartada |
|---|---|---|---|
| **Haskell (GHC 9.10)** | o compilador inteiro: léxico, sintaxe, inferência, geração | É a linguagem em que compiladores são escritos, e o motivo é concreto: tipos de dados algébricos descrevem AST sem cerimônia, casamento de padrão exaustivo é verificado pelo compilador, e `Either`/`StateT` dão propagação de erro e geração de nomes frescos sem infraestrutura. Algoritmo W é literalmente mais curto em Haskell que o pseudocódigo do artigo original | **Python** ou **TypeScript**: faria o mesmo em mais linhas e sem exaustividade verificada. Um caso de AST esquecido viraria bug em execução em vez de erro de compilação |
| **`mtl` (`StateT` sobre `Either`)** | contador de variáveis de tipo frescas e de rótulos, propagação de erro | A inferência precisa de duas coisas ao mesmo tempo: estado (próxima variável fresca) e falha (erro de unificação). A pilha `StateT Int (Either String)` dá as duas com `lift`, sem nenhuma plumbing manual | Passar o contador à mão por todos os casos: ~40 pontos de ruído onde o erro de esquecer de propagar é invisível |
| **`containers` (`Data.Map`, `Data.Set`)** | ambiente de tipos, substituições, variáveis livres | Substituição é um mapa e `ftv` é um conjunto — usar as estruturas certas deixa `composeSubst` em uma linha e correta | Listas de pares: `O(n)` e, pior, duplicatas silenciosas |
| **Nenhuma dependência externa** | — | O projeto compila com um `ghc` e nada mais. Zero resolução de pacotes, zero rede, zero `cabal update` quebrando o CI de alguém dois anos depois | **megaparsec** / **alex+happy**: dariam o parser mais rápido de escrever. Descartados porque escrever o lexer e o parser à mão é parte do que o projeto demonstra, e porque controlar linha e coluna nas mensagens de erro é mais fácil sem gerador |
| **Bytecode do P01 como alvo** | `Bytecode.hs`, `Codegen.hs` | Compilar para um alvo **que existe e é verificável** muda o projeto de qualidade: a saída roda em duas VMs independentes escritas em linguagens diferentes. Qualquer erro de layout aparece como resultado errado num teste, não como teoria | **LLVM**: alvo mais sério, mas a cadeia de verificação passaria a depender de uma ferramenta de terceiros gigante. Entra no roadmap como segundo backend |
| **Testes em quatro categorias** | `tests/run_tests.sh` | Testar o que o compilador **recusa** é tão importante quanto o que ele aceita, e a categoria `phase2` codifica uma afirmação arquitetural que de outra forma seria só uma frase no README | Só testes positivos: um verificador que aceita tudo passa em 100% deles |
| **Bash** | build e testes | Mesmo padrão do P01: o CI roda em Linux, e o harness precisa invocar dois binários de projetos diferentes | — |
| **GitHub Actions** | CI que **clona e compila o P01** para rodar os testes de ponta a ponta | A dependência entre os dois projetos é real, então o CI a exercita de verdade: clona o `metal-vm`, compila com cmake, e roda os programas forge nele. Se o P01 mudar o formato do bytecode, este CI quebra — que é exatamente o que se quer | Copiar a VM para dentro deste repo: esconderia justamente o acoplamento que o teste existe para vigiar |

## Decisões e trade-offs

### Por que primeira ordem primeiro

O caminho curto seria restringir a linguagem para que só programas de primeira
ordem fossem **tipáveis** — assim nada seria recusado pelo backend e o projeto
pareceria completo.

Foi o contrário: o verificador implementa Hindley-Milner inteiro, e o backend
recusa o que não sabe baixar, com mensagem que diz exatamente por quê e remete
ao desenho da solução. Isso custa três testes "falhando de propósito", e em
troca o projeto é honesto sobre onde está a fronteira — e a fronteira fica
verificada por teste em vez de descrita em prosa.

### Uma instrução nova resolve closures

O levantamento está em [docs/PHASE2.md](docs/PHASE2.md): closure é um array
`[endereço, livres...]` — e o P01 já tem arrays com coleta de lixo — e falta
**uma** instrução, `CALLI nargs`, para chamada indireta. Nem `OP_CLOSURE` é
necessário: alocar é `NEWARR` + `ASET`, que já existem.

Saber o tamanho exato da mudança (~45 linhas nas duas VMs, ~150 no compilador)
é o que separa "não implementei" de "não implementei ainda".

### `print` devolve o que imprime

`print : Int -> Int` em vez de `Int -> ()`. Assim `print a; print b` tipa sem a
linguagem precisar de tipo unitário, e toda expressão tem valor — o que mantém
a invariante do gerador de código (toda expressão deixa exatamente um valor na
pilha) sem caso especial.

Custo: `print` não é `IO`, e a linguagem não distingue efeito de valor. Para
uma linguagem de 900 linhas cujo objetivo é inferência, é o trade-off certo.

### Comparações não associam

`a < b < c` é erro de sintaxe, decidido na gramática. Em C aquilo compila e
compara um booleano com um inteiro. Preferi que o parser recuse.

### Declarações veem só as anteriores

Sem recursão mútua entre declarações de topo: `inferProgram` processa em ordem e
cada declaração só vê as já processadas. Suportar mútua exigiria calcular
componentes fortemente conexos do grafo de dependências e generalizar por
componente — está no roadmap, e o teste `mutua.fg` contorna com auto-recursão.

### O bug que a invariante de pilha quase deixou passar

O gerador compila o operando direito de uma operação binária com a altura de
pilha **já incrementada**, porque o operando esquerdo ocupa um slot. A primeira
versão não fazia esse ajuste: um `let` dentro do operando direito escolhia o
slot do operando esquerdo e o sobrescrevia.

O sintoma seria resultado numérico errado, **sem nenhum erro** — nem do
compilador, nem da VM, nem do verificador de tipos. Foi pego ao escrever o
comentário que explicava a invariante, antes de rodar. O teste `slots.fg`
existe para que não volte.

## Limites conhecidos

- **`let rec` local não compila.** Recursão local exige uma closure que
  referencia a si mesma: alocar, guardar no slot e só então gravar o próprio
  endereço num campo dela. O coletor do P01 lida com o ciclo sem nada extra,
  então é um incremento pequeno — mas é um incremento. `let rec` de topo
  funciona, e `tests/phase2/let_rec_local.fg` documenta a limitação executando.
- **Sem chamada de cauda.** `let rec` de topo recursiva consome um frame por
  nível, e a VM tem 4.096. Uma recursão de 5.000 níveis estoura — com erro
  reportado, não corrupção. É o que impede o teste de GC de usar recursão
  profunda em vez de alocar várias closures por nível.
- **Closures alocam sempre.** Não há análise de escape nem especialização de
  chamada conhecida: `compose dobra mais1` aloca três closures. O caminho de
  chamada direta evita isso só quando a aridade é exata.
- **Sem recursão mútua** entre declarações de topo.
- **Tipos:** só `Int` e `Bool`. Sem ponto flutuante, string, lista, tupla,
  registro ou tipo de dado do usuário. O P01 tem arrays no heap e o compilador
  ainda não os expõe.
- **Sem otimização alguma.** Nenhuma dobra de constantes, nenhuma eliminação de
  código morto, nenhuma chamada de cauda. `fib 20` gera exatamente o que o
  programa diz.
- **Mensagens de erro de tipo não têm posição.** O léxico e a sintaxe reportam
  linha e coluna; a inferência reporta só o nome da declaração. Carregar
  posição pela unificação exige anotar a AST com spans — é um refactor
  conhecido, não um mistério.
- **As outras 14 linguagens do plano do P02 não começaram.** O que existe é o
  eixo Haskell → bytecode. OCaml, F#, os Lisps, Prolog, as provas em
  Lean/Coq/Agda/Idris/Isabelle, o TLA+ e o backend WebAssembly estão no
  roadmap.

## Roadmap

1. ~~**Fase 2: closures.**~~ **Concluída.** `CALLI` nas duas VMs do P01 e
   conversão de closures no forge. Os três arquivos saíram de `tests/phase2/`,
   que era o critério declarado. Detalhes e as três correções ao desenho
   original em [docs/PHASE2.md](docs/PHASE2.md).
2. **`let rec` local**, a última lacuna do backend: closure que referencia a si
   mesma.
3. **Porte do verificador para OCaml**, com a mesma suíte. É a comparação que
   o P02 promete: o mesmo Algoritmo W em Haskell e em OCaml, medido em linhas,
   em legibilidade e em tempo de compilação.
3. **Posição na AST**, para erros de tipo apontarem a linha.
4. **Prova de soundness em Lean 4**: progresso e preservação para o núcleo da
   linguagem, linkados do README para o código que eles garantem.
5. **Backend WebAssembly** (`.wat` escrito à mão primeiro), para ter dois
   alvos e poder comparar a geração de código.
6. **Recursão mútua** via componentes fortemente conexos.
7. ~~**Regras de tipo em Prolog**~~ **Concluída** — e com a expectativa
   refutada: o algoritmo *não* é Prolog de graça. O `=/2` não faz teste de
   ocorrência, e a variante que serve (`unify_with_occurs_check/2`) não é o
   padrão. O ganho veio do parser, onde as DCG são a gramática: **338 linhas
   contra 494 da referência.** Ver [ports/README.md](ports/README.md).
8. **Interpretador meta-circular em Scheme**, para o eixo de homoiconicidade e
   macros. **Racket e Common Lisp já entraram pelo outro lado** — como portes
   do verificador — e a comparação entre os dois deu o achado mais preciso do
   diretório: a única diferença de desenho entre eles é que Racket tem
   `racket/match` e **ANSI CL não tem casamento de padrão nenhum**, e isso
   custa **18 linhas (4,5 %)**. Menos do que eu esperava: o preço é de
   legibilidade, não de volume.

## Aprendizados

- **"Uma instrução" era mesmo uma instrução.** O documento de desenho da Fase
  2 estimou o custo antes de implementar: 1 opcode novo, ~45 linhas nas duas
  VMs, ~150 no compilador. O real foi 1 opcode, ~45 linhas e ~120. Estimar
  antes e conferir depois é o que transforma "não implementei" em "não
  implementei ainda".
- **O desenho errou três detalhes, e o código os encontrou.** A closure não
  pode ser desempilhada (precisa ficar como slot 0); currificar tudo no caminho
  genérico unifica três casos em um; e provar que o coletor recicla closures
  exigiu um builtin `gc` que não estava previsto. O documento foi corrigido em
  vez de reescrito, para que a diferença fique visível.
- **Um comentário que explica uma invariante encontra bugs antes do teste.** O
  bug de slot do operando direito apareceu enquanto eu escrevia por que a
  invariante valia — e não valia.
- **Testar o que o compilador recusa é metade da suíte.** Seis dos 25 testes
  verificam mensagens de erro. Um verificador de tipos que aceita tudo passa em
  qualquer conjunto de programas válidos.
- **A categoria `phase2` transformou uma frase de README em teste.** "O
  verificador é mais geral que o backend" era uma afirmação; agora é uma
  verificação que quebra se deixar de ser verdade.
- **Compilar para um alvo que existe muda a natureza do projeto.** Não há como
  se enganar sobre o gerador de código quando a saída tem que rodar em duas VMs
  escritas por outra pessoa — ainda que essa pessoa seja você mesmo, dois
  projetos atrás.
- **Hindley-Milner é mais curto do que parece e mais sutil do que parece.** São
  127 linhas de inferência. A ordem de composição das substituições e o momento
  da generalização no `let rec` são os dois pontos onde errar não dá erro: dá um
  tipo menos geral, num programa que ainda compila.

## Estado atual

| Parte | Estado |
|---|---|
| Léxico com linha e coluna | ✅ |
| Parser por descida recursiva, precedência explícita | ✅ |
| Inferência de Hindley-Milner (Algoritmo W) | ✅ completa, com teste de ocorrência |
| Polimorfismo do `let` | ✅ verificado por teste em dois tipos |
| Geração de bytecode, primeira ordem | ✅ |
| **Closures, ordem superior, aplicação parcial** | ✅ Fase 2, com 1 instrução nova na VM |
| Captura de variável livre, composição | ✅ |
| Builtins como valor (`print`, `gc`) | ✅ via invólucro gerado |
| Identidade de bytes com o montador do P01 | ✅ 16/16 |
| Execução nas três configurações de VM do P01 | ✅ switch, goto e Rust |
| Suíte de testes | ✅ 39/39 |
| CI que clona e compila o P01 | ✅ verde |
| `let rec` local | ⬜ última lacuna do backend |
| Porte para OCaml / F# / Lisps / Prolog | ⬜ |
| Provas em Lean / Coq / Agda / Idris / Isabelle | ⬜ |
| Backend WebAssembly | ⬜ |
| Especificação em TLA+ | ⬜ |

## Licença

MIT.
