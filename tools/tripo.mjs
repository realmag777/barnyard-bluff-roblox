// Tripo3D API helper for Barnyard Bluff (stage 11 asset swap).
// The API key is read from .env (TRIPO_API_KEY=...), which git ignores. Never print it.
//
// Usage (from the project folder):
//   node tools/tripo.mjs balance
//   node tools/tripo.mjs image <image.png> <outDir> [faceLimit]   image -> textured 3D model (GLB)
//   node tools/tripo.mjs rig <taskId> <outDir> [rigType]            auto-rig a generated model (FBX)
//   node tools/tripo.mjs convert <taskId> <outDir> [faceLimit]      convert to FBX (center-bottom pivot)
//   node tools/tripo.mjs task <taskId>                              show a task
// Each command prints the task id, credits used and where the files went.

import fs from "node:fs";
import path from "node:path";

const API = "https://openapi.tripo3d.ai/v3";
const POLL_SECONDS = 5;
const MAX_WAIT_SECONDS = 900;
const DEFAULT_FACE_LIMIT = 15000; // Roblox: at most 20,000 triangles per mesh

function apiKey() {
	const env = fs.readFileSync(new URL("../.env", import.meta.url), "utf8");
	const match = env.match(/^TRIPO_API_KEY=(\S+)/m);
	if (!match) throw new Error("TRIPO_API_KEY missing in .env");
	return match[1];
}

async function call(method, endpoint, body, isForm) {
	const headers = { Authorization: "Bearer " + apiKey() };
	if (body && !isForm) headers["Content-Type"] = "application/json";
	const response = await fetch(API + endpoint, {
		method,
		headers,
		body: body ? (isForm ? body : JSON.stringify(body)) : undefined,
	});
	const json = await response.json().catch(() => ({}));
	if (!response.ok || json.code !== 0) {
		throw new Error(`${method} ${endpoint} -> HTTP ${response.status} ${JSON.stringify(json).slice(0, 400)}`);
	}
	return json.data;
}

async function upload(file) {
	const form = new FormData();
	const bytes = fs.readFileSync(file);
	const type = file.toLowerCase().endsWith(".png") ? "image/png" : "image/jpeg";
	form.append("file", new Blob([bytes], { type }), path.basename(file));
	const data = await call("POST", "/files", form, true);
	return data.file_token;
}

async function waitForTask(taskId) {
	let waited = 0;
	while (waited < MAX_WAIT_SECONDS) {
		const task = await call("GET", "/tasks/" + taskId);
		if (["success", "failed", "cancelled", "banned", "expired"].includes(task.status)) return task;
		process.stdout.write(`  ${task.status} ${task.progress ?? ""}%\r`);
		await new Promise((resolve) => setTimeout(resolve, POLL_SECONDS * 1000));
		waited += POLL_SECONDS;
	}
	throw new Error("task " + taskId + " did not finish in time");
}

async function download(url, outDir, name) {
	fs.mkdirSync(outDir, { recursive: true });
	const response = await fetch(url);
	if (!response.ok) throw new Error("download failed HTTP " + response.status);
	const extension = new URL(url).pathname.split(".").pop().split("?")[0];
	const file = path.join(outDir, name + "." + extension);
	fs.writeFileSync(file, Buffer.from(await response.arrayBuffer()));
	return file;
}

async function finish(task, outDir, name) {
	console.log(`task ${task.task_id} ${task.type}: ${task.status}, credits ${task.credits_consumed}`);
	if (task.status !== "success") {
		console.log("error:", task.error_code, task.error_message);
		process.exitCode = 1;
		return;
	}
	fs.mkdirSync(outDir, { recursive: true });
	fs.writeFileSync(path.join(outDir, name + ".task.json"), JSON.stringify(task, null, 2));
	for (const [key, value] of Object.entries(task.output || {})) {
		if (typeof value === "string" && value.startsWith("http")) {
			const file = await download(value, outDir, name + "_" + key);
			console.log(`  ${key} -> ${file} (${fs.statSync(file).size} bytes)`);
		}
	}
}

const [command, a, b, c] = process.argv.slice(2);
if (command === "balance") {
	console.log(await call("GET", "/account/balance"));
} else if (command === "image") {
	const token = await upload(a);
	const { task_id } = await call("POST", "/generation/image-to-model", {
		input: token,
		model: "v3.1-20260211",
		texture: true,
		pbr: true,
		texture_quality: "standard",
		face_limit: Number(c) || DEFAULT_FACE_LIMIT,
	});
	console.log("image_to_model task", task_id);
	await finish(await waitForTask(task_id), b, "model");
} else if (command === "rig") {
	const check = await waitForTask((await call("POST", "/animations/rig-check", { input: a })).task_id);
	console.log("rig check:", JSON.stringify(check.output));
	const { task_id } = await call("POST", "/animations/rig", {
		input: a,
		model: "v2.5-20260210",
		rig_type: c || check.output?.rig_type || "quadruped",
		out_format: "fbx",
	});
	console.log("rig task", task_id);
	await finish(await waitForTask(task_id), b, "rigged");
} else if (command === "convert") {
	const { task_id } = await call("POST", "/models/convert", {
		input: a,
		format: "FBX",
		face_limit: Number(c) || DEFAULT_FACE_LIMIT,
		texture_size: 2048,
		texture_format: "PNG",
		pivot_to_center_bottom: true,
	});
	console.log("convert task", task_id);
	await finish(await waitForTask(task_id), b, "converted");
} else if (command === "task") {
	console.log(JSON.stringify(await call("GET", "/tasks/" + a), null, 2));
} else {
	console.log("commands: balance | image <png> <outDir> [faceLimit] | rig <taskId> <outDir> [rigType] | convert <taskId> <outDir> [faceLimit] | task <id>");
}
