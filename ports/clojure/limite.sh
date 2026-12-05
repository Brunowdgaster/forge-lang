#!/usr/bin/env bash
# limite.sh -- onde a ausencia de TCO na JVM morde este porte, medido.
#
#     bash ports/clojure/limite.sh
#
# ## Por que este arquivo existe
#
# O comentario no topo de `forge_check.clj` afirma que o limite de pilha NAO
# morde nos 23 casos de teste, porque a profundidade da recursao e
# proporcional a profundidade da ARVORE e nao ao tamanho do programa.
#
# Afirmar isso sem medir onde o limite ESTA seria o tipo de conclusao
# confortavel que este portfolio existe para evitar: "nao deu problema" e
# compativel com "o limite esta uma linha depois do meu maior teste".
#
# Entao este script gera programas forge com N expressoes encadeadas por `;`
# -- que e a construcao que aninha linearmente no tamanho do arquivo, porque o
# `;` associa a direita -- e procura a FRONTEIRA por busca binaria.
#
# O numero depende da JVM e da pilha configurada, e por isso o script MEDE em
# vez de afirmar um valor fixo.
set -uo pipefail
cd "$(dirname "$0")/../.."

PORTE="ports/clojure/forge_check.clj"
command -v clojure >/dev/null 2>&1 || { echo "clojure ausente" >&2; exit 127; }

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
    timeout 300 clojure "$PORTE" types "$TMP/p.fg" > "$TMP/out" 2> "$TMP/err"
    local c=$?
    # StackOverflowError nao e ExceptionInfo: ela escapa do `catch` do porte e
    # a JVM a imprime em stderr. Procurar o NOME e mais honesto que olhar so o
    # codigo de saida, porque um timeout tambem daria codigo != 0.
    if grep -q 'StackOverflow' "$TMP/err" 2>/dev/null; then return 1; fi
    [ $c -eq 0 ]
}

# Referencia: o Haskell aguenta o mesmo programa?
echo "--- a referencia em Haskell, no mesmo programa ---"
for n in 1000 5000 20000; do
    gera "$n"
    if timeout 300 ./build/forge types "$TMP/p.fg" > /dev/null 2>&1; then
        printf '  %6d encadeados: ok\n' "$n"
    else
        printf '  %6d encadeados: FALHOU\n' "$n"
    fi
done

echo "--- o porte em Clojure ---"
lo=0
hi=1
# Dobra ate falhar, para nao supor a ordem de grandeza.
while [ $hi -le 100000 ] && cabe $hi; do
    printf '  %6d encadeados: ok\n' "$hi"
    lo=$hi
    hi=$((hi * 2))
done
if [ $hi -gt 100000 ]; then
    echo "  nao estourou ate 100000 -- o limite esta acima do que vale medir"
    exit 0
fi
printf '  %6d encadeados: ESTOUROU a pilha\n' "$hi"

# Busca binaria na fronteira.
while [ $((hi - lo)) -gt $((lo / 10 + 1)) ]; do
    m=$(((lo + hi) / 2))
    if cabe $m; then lo=$m; else hi=$m; fi
done
echo
printf '  fronteira: aguenta %d, estoura em %d\n' "$lo" "$hi"

# ## A metrica desta linha estava ERRADA, e o numero publicado tambem
#
# A primeira versao usava `grep -c ';' tests/ok/*.fg`, que conta LINHAS
# contendo `;` -- nao ocorrencias -- e so olhava `tests/ok/`. Ela devolvia 5.
#
# O maximo real e 8, em tests/ok/closure_gc.fg, e apareceu quando o porte em
# Emacs Lisp mediu a mesma coisa com `tr -cd ';' | wc -c` e deu um numero
# diferente. Duas medicoes minhas discordando sobre o mesmo fato e o que
# levou a conferir qual estava certa.
#
# Consequencia: a folga publicada no ports/README.md era 192x (960/5) e o
# valor correto e 120x (960/8). Corrigido la tambem.
printf '  o maior caso de tests/ tem %d expressoes encadeadas\n' \
    "$(for f in tests/ok/*.fg tests/phase2/*.fg; do tr -cd ';' < "$f" | wc -c; done | sort -rn | head -1)"
