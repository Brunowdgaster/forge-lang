#!/usr/bin/env bash
# roda.sh — executa o verificador em Scheme com a interface do `forge`.
#
#     ./ports/scheme/roda.sh types prog.fg
#
# ## Por que `--r7rs`, e o que ele muda
#
# Guile tem um dialeto próprio com `use-modules`, e o modo R7RS tem de ser
# pedido. Sem `--r7rs`, o `(import (scheme base) ...)` do começo do arquivo é
# erro de sintaxe — e o erro fala de `import`, não de modo.
#
# A flag não é conveniência: ela é o que torna o arquivo um programa R7RS em
# vez de um programa Guile. Sem ela, o porte seria "Guile Scheme", e a
# afirmação do README sobre portabilidade seria falsa.
#
# ## Por que `--no-auto-compile`
#
# O Guile compila o arquivo para bytecode em `~/.cache/guile/` na primeira
# execução, e **escreve no stderr** enquanto faz isso:
#
#     ;;; compiling /caminho/forge-check.scm
#     ;;; compiled /home/.../forge-check.scm.go
#
# O `ports/verifica.sh` compara stderr byte a byte nos casos de erro. Essas
# duas linhas apareceriam na PRIMEIRA execução e não nas seguintes — o que
# daria um teste que falha uma vez e passa depois, o pior tipo de teste que
# existe.
#
# O custo é o tempo de interpretação a cada invocação, e nada neste projeto o
# mede: o `ports/verifica.sh` compara SAÍDA, não tempo.
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# A busca no PATH primeiro, e só depois nos caminhos fixos. É a lição do porte
# em Assembly do p01: um caminho absoluto chumbado funciona nesta máquina e
# falha no runner da CI, onde a ferramenta está em outro lugar.
achar_guile() {
    if command -v guile >/dev/null 2>&1; then
        command -v guile
        return 0
    fi
    if [ -n "${GUILE:-}" ] && [ -x "$GUILE" ]; then
        printf '%s\n' "$GUILE"
        return 0
    fi
    local cand
    for cand in /usr/bin/guile /usr/bin/guile-3.0 /usr/local/bin/guile; do
        [ -x "$cand" ] && { printf '%s\n' "$cand"; return 0; }
    done
    return 1
}

GU="$(achar_guile)" || {
    echo 'guile não encontrado (PATH, $GUILE)' >&2
    exit 127
}

exec "$GU" --r7rs --no-auto-compile -s "$AQUI/forge-check.scm" "$@"
