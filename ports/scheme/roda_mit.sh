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
# ## `</dev/null` não é cosmético, e não é suficiente
#
# O MIT entra no REPL depois de carregar, se houver um terminal. Sem a entrada
# fechada, o processo espera para sempre — e num harness isso é um teste que
# nunca termina, que é pior que um teste que falha.
#
# **E o `</dev/null` sozinho não basta.** A CI deste projeto travou 44 minutos
# numa linha que o tinha:
#
#     mit-scheme --version </dev/null 2>&1 | head -2 || true
#
# O `head -2` fecha o cano depois de duas linhas, e o banner do MIT tem mais.
# A escrita falha, o tratamento de erro abre o **depurador**, e o depurador do
# MIT lê do dispositivo de console — não do stdin. A entrada fechada não
# alcança isso.
#
# A regra que saiu disso, e que este runner segue: ao invocar o MIT, **nunca
# cortar a saída com `head`** e nunca engolir o retorno com `|| true`. Quem
# consome a saída aqui é o `ports/verifica.sh`, que a captura inteira antes de
# comparar — e é por isso que ele não sofre do mesmo problema.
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
