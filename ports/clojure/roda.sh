#!/usr/bin/env bash
# roda.sh — executa o verificador em Clojure com a interface do `forge`.
#
#     ./ports/clojure/roda.sh types prog.fg
#
# ## Por que `clojure` e não um jar compilado
#
# O pacote `clojure` do Debian não é a CLI oficial (`clj`): ele é um invólucro
# fino sobre `java -cp clojure.jar clojure.main`, e por isso `-M` e os demais
# argumentos do `deps.edn` NÃO existem aqui — medido, e o sintoma foi
# `FileNotFoundException: -M (No such file or directory)`, que parece erro de
# arquivo e é erro de interface.
#
# Compilar AOT com `clojurec1.12` produziria `.class` que teriam de ser
# ignorados pelo git ou versionados — e versionar bytecode num repositório que
# compara código-fonte seria ruído, pelo mesmo motivo registrado no
# `ports/racket/roda.sh`.
#
# O custo é a partida da JVM, medida em 1,7 a 2,6 s por invocação nesta
# máquina. O `ports/verifica.sh` compara SAÍDA e não tempo, então isso não
# afeta nenhuma afirmação do projeto — mas é a razão pela qual este porte é o
# mais lento dos oito, e dizer isso é melhor que deixar quem rodar descobrir.
set -uo pipefail

AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

achar_clojure() {
    local cand
    if command -v clojure >/dev/null 2>&1; then command -v clojure; return 0; fi
    if [ -n "${CLOJURE:-}" ] && [ -x "$CLOJURE" ]; then printf '%s\n' "$CLOJURE"; return 0; fi
    for cand in /usr/bin/clojure /usr/bin/clojure1.12 /usr/local/bin/clojure; do
        [ -x "$cand" ] && { printf '%s\n' "$cand"; return 0; }
    done
    return 1
}

CJ="$(achar_clojure)" || { echo 'clojure não encontrado (PATH, $CLOJURE)' >&2; exit 127; }

exec "$CJ" "$AQUI/forge_check.clj" "$@"
