#!/usr/bin/env bash
# roda_mit.sh — o MESMO arquivo do porte, no MIT/GNU Scheme.
#
#     ./ports/scheme/roda_mit.sh types prog.fg
#
# ## Por que existe um segundo runner para um só arquivo
#
# Pelo mesmo motivo que o `p09-silicon` roda o mesmo Verilog no Icarus e no
# Verilator: **duas implementações independentes concordando** dizem que o
# resultado não depende de nenhuma delas. Uma só diz apenas que o arquivo roda
# naquela.
#
# E aqui isso não foi teoria. O MIT recusou o arquivo na primeira tentativa:
#
#     ;Unbound variable: char-whitespace?
#
# `char-whitespace?` está em `(scheme char)`, não em `(scheme base)` — o
# import estava **errado pelo padrão**, e o Guile rodou os 23 casos sem
# reclamar porque oferece os predicados de qualquer forma.
#
# O Guile deu 23/23 sobre um import inválido. A segunda implementação é o que
# transformou isso num erro visível.
#
# ## As duas diferenças de invocação, e o que elas dizem
#
# | | Guile | MIT |
# |---|---|---|
# | pedir modo R7RS | `--r7rs` | não precisa — é o padrão |
# | carregar e sair | `-s arquivo` | `--load arquivo` |
# | passar argumentos | depois do arquivo | depois de `--` |
#
# E a terceira, que está no porte e não aqui: `(command-line)` devolve coisas
# diferentes nas duas, as duas dentro do padrão. Ver o comentário em
# `forge-check.scm`.
#
# ## `</dev/null` não é cosmético
#
# O MIT entra no REPL depois de carregar, se houver um terminal. Sem a entrada
# fechada, o processo espera para sempre — e num harness isso é um teste que
# nunca termina, que é pior que um teste que falha.
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

achar_mit() {
    if command -v mit-scheme >/dev/null 2>&1; then
        command -v mit-scheme
        return 0
    fi
    if [ -n "${MIT_SCHEME:-}" ] && [ -x "$MIT_SCHEME" ]; then
        printf '%s\n' "$MIT_SCHEME"
        return 0
    fi
    local cand
    for cand in /usr/bin/mit-scheme /usr/local/bin/mit-scheme; do
        [ -x "$cand" ] && { printf '%s\n' "$cand"; return 0; }
    done
    return 1
}

MIT="$(achar_mit)" || {
    echo 'mit-scheme não encontrado (PATH, $MIT_SCHEME)' >&2
    exit 127
}

exec "$MIT" --quiet --load "$AQUI/forge-check.scm" -- "$@" </dev/null
