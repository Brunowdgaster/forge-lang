#!/usr/bin/env bash
# run_tests.sh — suíte do forge, em quatro partes.
#
#   uso: bash tests/run_tests.sh [caminho/forge] [caminho/fvm]
#
# As quatro partes, e por que cada uma existe:
#
#   ok/      compila, roda na VM do P01 e compara a saída. É o teste de ponta
#            a ponta: linguagem -> bytecode -> execução.
#   err/     o VERIFICADOR DE TIPOS tem de recusar, com a mensagem esperada.
#            Testar o que o compilador rejeita é tão importante quanto testar
#            o que ele aceita — um verificador que aceita tudo passa em
#            qualquer suíte de programas válidos.
#   phase2/  `forge check` tem de ACEITAR e `forge build` tem de recusar
#            citando a Fase 2. É o que prova que a limitação está no backend e
#            não no sistema de tipos; se um dia o check passar a recusar, a
#            suíte acusa a regressão.
#   bytes    o mesmo programa montado pelo forge e pelo montador em C do P01
#            tem de dar bytes idênticos. Garante que o gerador de código não
#            divergiu do formato .fbc.
set -u

FORGE=${1:-"$(dirname "$0")/../build/forge"}
VM=${2:-"$(dirname "$0")/../../p01-metal-vm/build-switch/fvm"}
HERE=$(cd "$(dirname "$0")" && pwd)

[ -x "$FORGE" ] || { echo "forge nao encontrado em $FORGE; rode bash build.sh" >&2; exit 2; }
[ -x "$VM" ]    || { echo "fvm nao encontrado em $VM; compile o P01 primeiro"  >&2; exit 2; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

pass=0
fail=0

ok()   { printf 'ok   %-24s %s\n' "$1" "${2:-}"; pass=$((pass+1)); }
bad()  { printf 'FAIL %-24s %s\n' "$1" "${2:-}"; fail=$((fail+1)); }

# ----------------------------------------------------------------- ok/
echo "--- ok: compila, roda, compara saida ---"
for src in "$HERE"/ok/*.fg; do
    name=$(basename "$src" .fg)
    exp="${src%.fg}.expected"
    [ -f "$exp" ] || continue

    if ! "$FORGE" build "$src" -o "$TMP/$name.fbc" 2>"$TMP/$name.err"; then
        bad "$name" "forge build falhou: $(head -1 "$TMP/$name.err")"
        continue
    fi
    got=$("$VM" exec "$TMP/$name.fbc" 2>/dev/null)
    if [ "$got" = "$(cat "$exp")" ]; then
        ok "$name"
    else
        bad "$name" "esperado [$(tr '\n' '|' < "$exp")] obtido [$(printf '%s' "$got" | tr '\n' '|')]"
    fi
done

# ----------------------------------------------------------------- err/
echo
echo "--- err: o verificador de tipos tem de recusar ---"
for src in "$HERE"/err/*.fg; do
    name=$(basename "$src" .fg)
    exp="${src%.fg}.expected"
    [ -f "$exp" ] || continue
    want=$(cat "$exp")

    if "$FORGE" check "$src" >/dev/null 2>"$TMP/$name.err"; then
        bad "$name" "aceitou um programa que devia recusar"
    elif grep -qF "$want" "$TMP/$name.err"; then
        ok "$name" "recusou: $want"
    else
        bad "$name" "recusou, mas sem '$want': $(head -1 "$TMP/$name.err")"
    fi
done

# ----------------------------------------------------------------- phase2/
echo
echo "--- phase2: check aceita, build recusa ---"
for src in "$HERE"/phase2/*.fg; do
    name=$(basename "$src" .fg)
    exp="${src%.fg}.expected"
    [ -f "$exp" ] || continue
    want=$(cat "$exp")

    if ! "$FORGE" check "$src" >/dev/null 2>"$TMP/$name.chk"; then
        bad "$name" "o verificador recusou um programa bem tipado: $(head -1 "$TMP/$name.chk")"
        continue
    fi
    if "$FORGE" build "$src" -o "$TMP/$name.fbc" 2>"$TMP/$name.err"; then
        bad "$name" "o backend gerou codigo que nao deveria conseguir gerar"
    elif grep -qF "$want" "$TMP/$name.err"; then
        ok "$name" "tipou, nao baixou (correto)"
    else
        bad "$name" "recusou sem citar '$want': $(head -1 "$TMP/$name.err")"
    fi
done


# ----------------------------------------------------------------- wat/
#
# O backend de WebAssembly, em DUAS metades que valem o mesmo:
#
#   1. todo programa de PRIMEIRA ORDEM sai com a mesma saida que a VM do P01
#      -- dois backends sem nada em comum chegando ao mesmo numero;
#   2. todo programa de ORDEM SUPERIOR e RECUSADO, com mensagem citando o
#      motivo.
#
# A segunda metade e a que impede a afirmacao de inflar. O backend WAT nao
# suporta closure, e isso esta dito no README -- mas uma limitacao que ninguem
# testa e uma limitacao que se torna defeito silencioso no dia em que o codigo
# mudar. E a mesma convencao de `tests/phase2`, onde `check` aceita e `build`
# recusa.
echo
echo "--- wat: o backend de WebAssembly ---"
# E PULAR AQUI JA PRODUZIU VERDE POR OMISSAO, achado numa auditoria.
#
# O `wabt` estava instalado na CI -- mas no job `portes`, que nao roda esta
# secao. Entao o backend de WebAssembly nao era verificado em NENHUM job, e a
# CI ficava verde. Pior: o job `portes` imprime `wat2wasm --version`, o que
# faz a cobertura PARECER existir para quem le o log procurando o nome.
#
# Verde porque a ferramenta esta ausente nao e evidencia. Agora `FORGE_EXIGE=1`
# recusa pular, e a CI o define -- mesma convencao do P02_PROVAS_EXIGE das
# provas formais e do QLAB_EXIGE do p10-query-lab.
exige_ou_pula() {  # $1 = ferramenta, $2 = como obter
    if [ "${FORGE_EXIGE:-0}" = "1" ]; then
        echo "  FALHA: $1 ausente e FORGE_EXIGE=1 -- $2"
        echo "         (verde porque a ferramenta esta ausente nao e evidencia)"
        fail=$((fail + 1))
        return 1
    fi
    echo "  ($1 ausente -- $2; secao pulada)"
    return 1
}

if ! command -v wat2wasm >/dev/null 2>&1; then
    exige_ou_pula wat2wasm "pacote wabt" || true
elif ! command -v node >/dev/null 2>&1; then
    exige_ou_pula node "pacote nodejs" || true
else
    mkdir -p "$TMP/wat"
    n_ok=0
    n_rec=0
    for src in "$HERE"/ok/*.fg; do
        name=$(basename "$src" .fg)
        exp="${src%.fg}.expected"
        [ -f "$exp" ] || continue

        if "$FORGE" wat "$src" > "$TMP/wat/$name.wat" 2>"$TMP/wat/$name.err"; then
            if ! wat2wasm "$TMP/wat/$name.wat" -o "$TMP/wat/$name.wasm" 2>>"$TMP/wat/$name.err"; then
                bad "wat/$name" "wat2wasm recusou o modulo gerado: $(head -1 "$TMP/wat/$name.err")"
                continue
            fi
            got=$(node "$HERE/../tools/roda_wasm.mjs" "$TMP/wat/$name.wasm" 2>>"$TMP/wat/$name.err")
            if [ "$got" = "$(cat "$exp")" ]; then
                ok "wat/$name" "WAT == VM"
                n_ok=$((n_ok+1))
            else
                bad "wat/$name" "esperado [$(tr '\n' '|' < "$exp")] obtido [$(printf '%s' "$got" | tr '\n' '|')]"
            fi
        else
            # A RECUSA tem de citar um motivo CONCRETO. Uma recusa generica
            # ("nao suportado") passaria neste teste sem dizer nada a quem le,
            # e esconderia uma recusa por bug atras de uma recusa por projeto.
            if grep -qE 'closure|SATURADA|chamada indireta|nomes de topo|let rec' "$TMP/wat/$name.err"; then
                ok "wat/$name" "recusado citando o motivo"
                n_rec=$((n_rec+1))
            else
                bad "wat/$name" "recusou sem citar motivo: $(head -1 "$TMP/wat/$name.err")"
            fi
        fi
    done

    # As duas metades tem de ser NAO VAZIAS. Se um dia o backend aceitar tudo,
    # ou recusar tudo, o placar acima continuaria verde -- e seria mentira.
    if [ "$n_ok" -gt 0 ] && [ "$n_rec" -gt 0 ]; then
        ok "wat/cobertura" "$n_ok programas iguais a VM, $n_rec recusados por projeto"
    else
        bad "wat/cobertura" "esperava as duas metades nao vazias, e deu ok=$n_ok rec=$n_rec"
    fi

    # SEGUNDO EXECUTOR, como Icarus + Verilator no p09-silicon: se os dois
    # concordam, o resultado nao depende de um runtime especifico.
    #
    # A comparacao e por PADRAO DE BITS de 64 bits, e nao por texto. O
    # `wasm-interp` imprime i64 SEM SINAL: o -7 do arit.fg sai como
    # 18446744073709551609. Comparar o texto cru acusaria divergencia em todo
    # numero negativo, e a divergencia estaria no IMPRESSOR, nao no programa.
    if command -v wasm-interp >/dev/null 2>&1; then
        div=""
        for name in arit bool fib mutua polimorfismo shadow slots const; do
            [ -f "$TMP/wat/$name.wasm" ] || continue
            a=$(node "$HERE/../tools/roda_wasm.mjs" "$TMP/wat/$name.wasm" 2>/dev/null \
                | python3 -c 'import sys
for l in sys.stdin:
    l = l.strip()
    if l:
        print(int(l) % (1 << 64))')
            b=$(wasm-interp --host-print --run-all-exports "$TMP/wat/$name.wasm" 2>/dev/null \
                | sed -n 's/.*host\.print(i64:\(-\?[0-9]*\)).*/\1/p')
            [ "$a" = "$b" ] || div="$div $name"
        done
        if [ -z "$div" ]; then
            ok "wat/dois-runtimes" "node == wasm-interp (padrao de bits), nos 8 modulos"
        else
            bad "wat/dois-runtimes" "divergiram:$div"
        fi
    else
        echo "  (wasm-interp ausente -- sem segunda opiniao sobre o mesmo .wasm)"
    fi
fi
# ----------------------------------------------------------------- bytes
echo
echo "--- bytes: forge e o montador do P01 concordam ---"
for src in "$HERE"/ok/*.fg; do
    name=$(basename "$src" .fg)

    "$FORGE" build "$src" -o "$TMP/$name.direto.fbc" 2>/dev/null || continue
    "$FORGE" emit "$src" > "$TMP/$name.fasm" 2>/dev/null || continue
    "$VM" asm "$TMP/$name.fasm" -o "$TMP/$name.viaC.fbc" 2>/dev/null || {
        bad "$name" "o montador do P01 recusou o .fasm gerado"
        continue
    }
    if cmp -s "$TMP/$name.direto.fbc" "$TMP/$name.viaC.fbc"; then
        ok "$name" "bytes identicos"
    else
        bad "$name" "bytes divergem entre forge e montador do P01"
        cmp "$TMP/$name.direto.fbc" "$TMP/$name.viaC.fbc" || true
    fi
done

echo
echo "$pass passaram, $fail falharam"

# ---------------------------------------------- o rotulo da CI, conferido
#
# ESTE ROTULO ESTAVA ERRADO: dizia "suite completa (39 verificacoes)" com esta
# suite somando 57. Contagem escrita a mao, conferida por ninguem, envelhecida
# em silencio -- exatamente como o "11 casos x 10 portes" do p01-metal-vm.
#
# Agora o numero do rotulo e lido do arquivo da CI e comparado com o que esta
# suite realmente soma. Divergir e FALHA.
#
# O grep le a linha `- name:`, e nao qualquer linha do arquivo: um grep
# ingenuo acharia o "39" escrito NESTE comentario, que e o erro que a guarda
# equivalente do p01 cometeu na primeira execucao.
CI_YML=".github/workflows/ci.yml"
if [ -f "$CI_YML" ] && [ "$fail" -eq 0 ]; then
    decl=$(grep -E '^[[:space:]]*-[[:space:]]*name:' "$CI_YML"            | grep -oE 'suite completa \([0-9]+ verificacoes\)'            | grep -oE '[0-9]+' | head -1)
    total=$((pass + fail))
    if [ -n "$decl" ] && [ "$decl" != "$total" ]; then
        echo
        echo "FALHA: a CI diz 'suite completa ($decl verificacoes)' e esta"
        echo "       suite soma $total. Corrija o rotulo em $CI_YML --"
        echo "       ele nao e decoracao."
        exit 1
    fi
    [ -n "$decl" ] && echo "o rotulo da CI confere: $decl verificacoes"
fi

[ "$fail" -eq 0 ]
