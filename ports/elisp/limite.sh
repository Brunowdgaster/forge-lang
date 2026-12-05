#!/usr/bin/env bash
# limite.sh -- onde `max-lisp-eval-depth` morde este porte, medido.
#
#     bash ports/elisp/limite.sh
#
# ## Por que este arquivo existe
#
# O cabecalho de `forge-check.el` afirma que o limite de recursao do Emacs e
# baixo -- 1600 nesta instalacao, contra os ~5000 quadros da JVM no porte
# Clojure. Afirmar isso sem medir onde o limite ESTA em termos do PROGRAMA
# seria o tipo de conclusao confortavel que este portfolio existe para
# evitar: "nao deu problema nos 23 casos" e compativel com "o limite esta uma
# linha depois do meu maior teste".
#
# E ja houve um erro exatamente assim aqui: no porte Clojure eu escrevi no
# comentario que ~6000 expressoes encadeadas estouravam, por ter transportado
# o numero de quadros medido para o numero de expressoes. O real era 960, cinco
# vezes menos, porque o parser gasta varios quadros por nivel da linguagem.
#
# Entao este script nao transporta nada: ele gera programas forge com N
# expressoes encadeadas por `;` -- a construcao que aninha linearmente no
# tamanho do arquivo, porque o `;` associa a direita -- e procura a FRONTEIRA
# por duplicacao seguida de busca binaria.
set -uo pipefail
cd "$(dirname "$0")/../.."

PORTE="ports/elisp/forge-check.el"
command -v emacs >/dev/null 2>&1 || { echo "emacs ausente" >&2; exit 127; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

gera() {
    local n=$1
    { printf 'let main =\n  print 0'
      for ((i = 1; i < n; i++)); do printf ';\n  print %d' "$i"; done
      printf '\n'
    } > "$TMP/p.fg"
}

cabe() {
    gera "$1"
    timeout 300 emacs -Q --batch -l "$PORTE" -- types "$TMP/p.fg" \
        > "$TMP/out" 2> "$TMP/err"
    local c=$?
    # `excessive-lisp-nesting` e o sinal que o Emacs levanta ao passar de
    # `max-lisp-eval-depth`. Procurar o NOME e mais honesto que olhar so o
    # codigo de saida, porque um timeout tambem daria codigo != 0 -- e porque
    # este porte e o unico onde o estouro e um erro Lisp nomeado em vez da
    # morte do processo.
    if grep -qE 'excessive-lisp-nesting|Lisp nesting exceeds' "$TMP/err" 2>/dev/null
    then return 1; fi
    [ $c -eq 0 ]
}

echo "--- o limite declarado pelo runtime ---"
printf '  max-lisp-eval-depth = %s\n' \
    "$(timeout 120 emacs -Q --batch --eval '(princ max-lisp-eval-depth)' 2>/dev/null)"

echo "--- a referencia em Haskell, no mesmo programa ---"
for n in 1000 5000 20000; do
    gera "$n"
    if timeout 300 ./build/forge types "$TMP/p.fg" > /dev/null 2>&1; then
        printf '  %6d encadeados: ok\n' "$n"
    else
        printf '  %6d encadeados: FALHOU\n' "$n"
    fi
done

echo "--- o porte em Emacs Lisp ---"
lo=0
hi=1
while [ $hi -le 100000 ] && cabe $hi; do
    printf '  %6d encadeados: ok\n' "$hi"
    lo=$hi
    hi=$((hi * 2))
done
if [ $hi -gt 100000 ]; then
    echo "  nao estourou ate 100000 -- o limite esta acima do que vale medir"
    exit 0
fi
printf '  %6d encadeados: ESTOUROU (excessive-lisp-nesting)\n' "$hi"

while [ $((hi - lo)) -gt $((lo / 10 + 1)) ]; do
    m=$(((lo + hi) / 2))
    if cabe $m; then lo=$m; else hi=$m; fi
done

echo
printf '  fronteira: aguenta %d, estoura em %d\n' "$lo" "$hi"
printf '  o maior caso de tests/ tem %d expressoes encadeadas\n' \
    "$(grep -o ';' tests/ok/*.fg tests/phase2/*.fg 2>/dev/null | cut -d: -f1 \
       | uniq -c | sort -rn | head -1 | awk '{print $1}')"
echo
echo "  O estouro aqui e CAPTURAVEL: o porte podia decidir o que fazer com"
echo "  ele, elevando max-lisp-eval-depth e tentando de novo. Nao faz isso de"
echo "  proposito -- o contrato e produzir a saida da referencia, e um porte"
echo "  que escondesse o proprio limite nao responderia a pergunta pela qual"
echo "  esta aqui."
