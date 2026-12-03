#!/usr/bin/env bash
# verifica.sh — compila as provas formais e confere que elas NÃO têm buracos.
#
#     ./proofs/verifica.sh              # pula o assistente que não estiver instalado
#     P02_PROVAS_EXIGE=1 ./proofs/verifica.sh   # pular passa a FALHAR (a CI usa)
#
# ## Compilar não é provar
#
# Este é o ponto do arquivo, e ele vale mais que o resto.
#
# Um arquivo de Coq compila com `Admitted` no lugar de `Qed` — e `Admitted`
# aceita o enunciado **sem prova nenhuma**, com um aviso que ninguém lê. Um
# arquivo de Agda compila com `postulate` — um axioma inventado.
#
# Então "a prova compilou" é uma afirmação sobre o arquivo ter sintaxe válida,
# e não sobre o teorema ser verdadeiro. As duas verificações abaixo são o que
# transforma uma coisa na outra:
#
#   * **Coq**: `Print Assumptions <teorema>` tem de responder
#     `Closed under the global context`. Qualquer outra resposta lista os
#     axiomas de que a prova depende — e a lista vazia é a única aceitável
#     aqui.
#   * **Agda**: a flag `--safe` no topo do arquivo recusa `postulate`,
#     `{-# TERMINATING #-}` e `trustMe`. O script confere que a flag ESTÁ no
#     arquivo, porque alguém poderia removê-la.
#
# E os dois scripts procuram `Admitted`/`admit`/`postulate` no texto, como
# terceira rede. É redundante de propósito: as três podem falhar por motivos
# diferentes.
set -u -o pipefail

cd "$(dirname "$0")/.."

EXIGE="${P02_PROVAS_EXIGE:-}"
falhas=0
pulados=0

cabecalho() { printf '\n\033[1m=== %s ===\033[0m\n' "$1"; }
ok()        { printf '  \033[32mOK\033[0m     %s\n' "$1"; }
falha()     { printf '  \033[31mFALHA\033[0m  %s\n' "$1"; falhas=$((falhas + 1)); }

pula() {
    if [ -n "$EXIGE" ]; then
        falha "$1 (P02_PROVAS_EXIGE=1: pular e falhar)"
    else
        printf '  \033[33mpulado\033[0m %s\n' "$1"
        pulados=$((pulados + 1))
    fi
}

# ------------------------------------------------------------------- Coq
cabecalho "Coq — Cálculo de Construções Indutivas"
if command -v coqc >/dev/null 2>&1; then
    echo "  $(coqc --version 2>&1 | head -1)"

    # A rede de texto, antes de compilar: se o arquivo tem `Admitted`, nem
    # vale gastar a compilação.
    if grep -nE '^\s*(Admitted|admit)\b' proofs/coq/Ocorrencia.v; then
        falha "o arquivo tem Admitted/admit — isso ACEITA o enunciado sem prova"
    else
        # A saída é CAPTURADA e só depois filtrada. Nunca `coqc | grep`: com
        # `pipefail`, o código de saída do coqc se perderia atrás do grep --
        # a lição que o p10-query-lab pagou.
        saida="$(coqc proofs/coq/Ocorrencia.v 2>&1)"
        ret=$?
        if [ "$ret" -ne 0 ]; then
            falha "coqc falhou (retorno $ret)"
            printf '%s\n' "$saida" | head -20 | sed 's/^/      /'
        else
            ok "compilou"
            # O que de fato importa: a prova não depende de axioma nenhum.
            if printf '%s\n' "$saida" | grep -q 'Closed under the global context'; then
                ok "Print Assumptions: fechada sob o contexto global (NENHUM axioma)"
            else
                falha "a prova depende de axiomas, ou o Print Assumptions não rodou:"
                printf '%s\n' "$saida" | head -12 | sed 's/^/      /'
            fi
        fi
    fi
else
    pula "coqc ausente"
fi

# ------------------------------------------------------------------ Agda
cabecalho "Agda — Teoria de Tipos de Martin-Löf"
if command -v agda >/dev/null 2>&1; then
    echo "  $(agda --version 2>&1 | head -1)"

    # A flag `--safe` é o que recusa postulados. Conferir que ela está no
    # arquivo é conferir que ninguém a tirou -- e sem ela a compilação
    # continuaria passando, o que é exatamente o problema.
    if grep -q '{-# OPTIONS --safe #-}' proofs/agda/Ocorrencia.agda; then
        ok "a flag --safe está no arquivo (recusa postulate e TERMINATING)"
    else
        falha "a flag --safe NÃO está no arquivo: um postulado passaria"
    fi

    if grep -nE '^\s*postulate\b' proofs/agda/Ocorrencia.agda; then
        falha "o arquivo tem postulate — isso é um axioma inventado"
    else
        # `--safe` também na linha de comando, além de no arquivo: se alguém
        # removesse a do arquivo, esta ainda pegaria.
        saida="$(agda --safe --no-libraries \
                      --library-file=/dev/null \
                      -i proofs/agda \
                      ${AGDA_STDLIB:+-i "$AGDA_STDLIB"} \
                      proofs/agda/Ocorrencia.agda 2>&1)"
        ret=$?
        if [ "$ret" -ne 0 ]; then
            # Sem a stdlib achada, tenta o modo normal (com as bibliotecas
            # registradas do sistema).
            saida="$(agda --safe proofs/agda/Ocorrencia.agda 2>&1)"
            ret=$?
        fi
        if [ "$ret" -ne 0 ]; then
            falha "agda --safe falhou (retorno $ret)"
            printf '%s\n' "$saida" | head -20 | sed 's/^/      /'
        else
            ok "verificou com --safe"
        fi
    fi
else
    pula "agda ausente"
fi

# --------------------------------------------------------------- placar
cabecalho "placar"
printf '  falhas: %d    pulados: %d\n' "$falhas" "$pulados"

if [ "$falhas" -gt 0 ]; then
    printf '\n\033[31mFALHOU\033[0m\n'
    exit 1
fi
if [ "$pulados" -gt 0 ]; then
    printf '\n\033[33mpassou, com %d pulado(s)\033[0m — use P02_PROVAS_EXIGE=1 para exigir todos\n' "$pulados"
else
    printf '\n\033[32mPASSOU\033[0m — o mesmo teorema em dois fundamentos, sem axiomas\n'
fi
