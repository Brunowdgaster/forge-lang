// roda_wasm.mjs -- executa um modulo .wasm e imprime o que ele imprimir.
//
// O `host.print` da forge tem tipo Int -> Int, e o involucro no proprio modulo
// cuida de devolver o valor. Aqui so acumulamos a saida, no MESMO formato que
// a VM do P01 produz: um inteiro decimal por linha.
//
// Node existe no runner da CI e nesta maquina sem instalar nada. O
// `wasm-interp --host-print` do wabt roda o MESMO .wasm e serve de segunda
// opiniao -- a mesma disciplina de Icarus + Verilator no p09-silicon.
import { readFileSync } from "fs";
const bytes = readFileSync(process.argv[2]);
const saida = [];
const { instance } = await WebAssembly.instantiate(bytes, {
  host: { print: (v) => saida.push(v.toString()) },
});
instance.exports.main();
if (saida.length) process.stdout.write(saida.join("\n") + "\n");
