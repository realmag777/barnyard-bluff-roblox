// Exports every script of Place1.rbxl into readable .luau files under src/,
// so the code can be read (and diffed) on GitHub without Roblox Studio.
// The place file stays the source of truth: after File -> Download a Copy, run
//   node tools/export_place_scripts.mjs
// again and commit both.
//
// Reads the Roblox binary place format (chunks INST / PROP / PRNT, LZ4 or
// ZSTD compressed) with no extra packages. Roblox's own default player
// scripts (PlayerModule etc.) are skipped.
//
// File names: Script -> Name.server.luau, LocalScript -> Name.client.luau,
// ModuleScript -> Name.luau. A script that has script children also gets a
// folder of the same name for them.

import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";

const ROOT = path.resolve(new URL("..", import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1"));
const PLACE = path.join(ROOT, "Place1.rbxl");
const OUT = path.join(ROOT, "src");
const SKIP_UNDER = ["PlayerModule", "RbxCharacterSounds", "ChatScript", "BubbleChat", "PlayerScriptsLoader"];
const SCRIPT_CLASSES = { Script: ".server.luau", LocalScript: ".client.luau", ModuleScript: ".luau" };

// Decompression ---------------------------------------------------------------------

function lz4Block(input, outputLength) {
	const out = Buffer.alloc(outputLength);
	let i = 0;
	let o = 0;
	while (i < input.length) {
		const token = input[i++];
		let literals = token >> 4;
		if (literals === 15) {
			let b;
			do {
				b = input[i++];
				literals += b;
			} while (b === 255);
		}
		input.copy(out, o, i, i + literals);
		i += literals;
		o += literals;
		if (i >= input.length) break;
		const offset = input[i] | (input[i + 1] << 8);
		i += 2;
		let match = token & 15;
		if (match === 15) {
			let b;
			do {
				b = input[i++];
				match += b;
			} while (b === 255);
		}
		match += 4;
		for (let k = 0; k < match; k++) {
			out[o] = out[o - offset];
			o++;
		}
	}
	return out;
}

function chunkData(buffer, start, compressed, uncompressed) {
	if (compressed === 0) return buffer.subarray(start, start + uncompressed);
	const data = buffer.subarray(start, start + compressed);
	const zstdMagic = data[0] === 0x28 && data[1] === 0xb5 && data[2] === 0x2f && data[3] === 0xfd;
	return zstdMagic ? zlib.zstdDecompressSync(data) : lz4Block(data, uncompressed);
}

// Readers ---------------------------------------------------------------------------

class Reader {
	constructor(buffer) {
		this.b = buffer;
		this.p = 0;
	}
	u8() {
		return this.b[this.p++];
	}
	u32() {
		const v = this.b.readUInt32LE(this.p);
		this.p += 4;
		return v;
	}
	string() {
		const length = this.u32();
		const s = this.b.subarray(this.p, this.p + length).toString("utf8");
		this.p += length;
		return s;
	}
	// Interleaved big-endian zigzag int32 array (optionally prefix-summed).
	interleaved(count, accumulate) {
		const values = new Array(count);
		let sum = 0;
		for (let n = 0; n < count; n++) {
			const raw =
				((this.b[this.p + n] << 24) |
					(this.b[this.p + count + n] << 16) |
					(this.b[this.p + 2 * count + n] << 8) |
					this.b[this.p + 3 * count + n]) >>> 0;
			const value = (raw >>> 1) ^ -(raw & 1);
			sum = accumulate ? sum + value : value;
			values[n] = sum;
		}
		this.p += 4 * count;
		return values;
	}
}

// Parse -----------------------------------------------------------------------------

const file = fs.readFileSync(PLACE);
if (file.subarray(0, 8).toString("latin1") !== "<roblox!") throw new Error("not a binary place file");
let p = 32;
const classes = {}; // classId -> { name, referents }
const instances = {}; // referent -> { className, name, source, parent }
while (p < file.length) {
	const name = file.subarray(p, p + 4).toString("latin1");
	const compressed = file.readUInt32LE(p + 4);
	const uncompressed = file.readUInt32LE(p + 8);
	const data = chunkData(file, p + 16, compressed, uncompressed);
	p += 16 + (compressed || uncompressed);
	const r = new Reader(data);
	if (name === "INST") {
		const classId = r.u32();
		const className = r.string();
		r.u8(); // object format
		const count = r.u32();
		const referents = r.interleaved(count, true);
		classes[classId] = { name: className, referents };
		for (const ref of referents) instances[ref] = { className, name: "", source: null, parent: -1 };
	} else if (name === "PROP") {
		const classId = r.u32();
		const propName = r.string();
		const type = r.u8();
		const cls = classes[classId];
		const isText = type === 0x01 || type === 0x1d; // String, ProtectedString
		if (cls && isText && (propName === "Name" || propName === "Source")) {
			for (const ref of cls.referents) {
				const value = r.string();
				if (propName === "Name") instances[ref].name = value;
				else instances[ref].source = value;
			}
		}
	} else if (name === "PRNT") {
		r.u8(); // version
		const count = r.u32();
		const children = r.interleaved(count, true);
		const parents = r.interleaved(count, true);
		for (let n = 0; n < count; n++) instances[children[n]].parent = parents[n];
	} else if (name === "END\0") {
		break;
	}
}

// Write -----------------------------------------------------------------------------

function chain(ref) {
	const names = [];
	let current = instances[ref];
	while (current) {
		names.unshift(current.name);
		current = instances[current.parent];
	}
	return names;
}

const hasScriptChild = new Set();
for (const inst of Object.values(instances)) {
	if (SCRIPT_CLASSES[inst.className] && SCRIPT_CLASSES[instances[inst.parent]?.className]) {
		hasScriptChild.add(inst.parent);
	}
}

fs.rmSync(OUT, { recursive: true, force: true });
let written = 0;
let bytes = 0;
for (const [ref, inst] of Object.entries(instances)) {
	const extension = SCRIPT_CLASSES[inst.className];
	if (!extension || inst.source === null) continue;
	const names = chain(Number(ref));
	if (names.some((n) => SKIP_UNDER.includes(n))) continue;
	const safe = names.map((n) => n.replace(/[<>:"/\\|?*]/g, "_"));
	const file = path.join(OUT, ...safe.slice(0, -1), safe[safe.length - 1] + extension);
	fs.mkdirSync(path.dirname(file), { recursive: true });
	fs.writeFileSync(file, inst.source.replace(/\r\n/g, "\n"));
	written++;
	bytes += inst.source.length;
	if (hasScriptChild.has(Number(ref))) fs.mkdirSync(file.replace(extension, ""), { recursive: true });
}
console.log(`exported ${written} scripts (${bytes} bytes) to ${path.relative(ROOT, OUT)}/`);
