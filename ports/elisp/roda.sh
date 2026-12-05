#!/usr/bin/env bash
# roda.sh -- executa o verificador em Emacs Lisp com a interface do `forge`.
#
#     ./ports/elisp/roda.sh types prog.fg
#
# ## O `-Q` nao e otimizacao, e requisito de correcao
#
# Sem ele, esta instalacao carrega os arquivos de site e IMPRIME em stdout:
#
#     Loading /etc/emacs/site-start.d/00debian.el (source)...
#     Loading /etc/emacs/site-start.d/50erlang-mode.el (source)...
#     ...
#
# Isso foi medido, e quebraria a comparacao byte a byte antes de qualquer
# questao de tipos -- com um sintoma que parece erro do porte e e configuracao
# do sistema. `-Q` equivale a `--no-init-file --no-site-file --no-site-lisp`.
#
# ## O `--` tambem e requisito
#
# Sem ele o Emacs tentaria interpretar `types` e o caminho do programa como
# OPCOES dele. Com ele, os argumentos chegam em `argv` -- incluindo o proprio
# `--`, medido: ("--" "types" "prog.fg"). O porte descarta o separador.
#
# ## Por que nao .elc
#
# Compilar para bytecode seria mais rapido, mas versionar `.elc` num
# repositorio que compara CODIGO-FONTE seria ruido, pelo mesmo motivo
# registrado em ports/racket/roda.sh e ports/clojure/roda.sh. O custo da
# partida do Emacs e pequeno: ele e o porte mais RAPIDO dos que nao compilam,
# bem abaixo da JVM do Clojure.
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

achar_emacs() {
    local cand
    if command -v emacs >/dev/null 2>&1; then command -v emacs; return 0; fi
    if [ -n "${EMACS:-}" ] && [ -x "$EMACS" ]; then printf '%s\n' "$EMACS"; return 0; fi
    for cand in /usr/bin/emacs /usr/bin/emacs-nox /usr/local/bin/emacs; do
        [ -x "$cand" ] && { printf '%s\n' "$cand"; return 0; }
    done
    return 1
}

EM="$(achar_emacs)" || { echo 'emacs nao encontrado (PATH, $EMACS)' >&2; exit 127; }

exec "$EM" -Q --batch -l "$AQUI/forge-check.el" -- "$@"
