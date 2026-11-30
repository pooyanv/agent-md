import { readFileSync } from "node:fs";
import { Worker } from "node:worker_threads";
import { pathToFileURL } from "node:url";
import path from "node:path";

const root = process.cwd();
const runtime = path.join(root, "node_modules/@met4citizen/headtts");
const request = JSON.parse(readFileSync(0, "utf8"));
const voice = ["af_heart", "am_michael"].includes(request.voice) ? request.voice : "af_heart";
const speed = Math.max(.75, Math.min(2, Number(request.speed) || 1));
const emit = value => new Promise((resolve, reject) => process.stdout.write(JSON.stringify(value) + "\n", error => error ? reject(error) : resolve()));
const worker = new Worker(path.join(runtime, "modules/worker-tts.mjs"), { stdout:true, stderr:true });
worker.stdout.pipe(process.stderr);
worker.stderr.pipe(process.stderr);
function ask(message, expected) {
  return new Promise((resolve, reject) => {
    const cleanup = () => {
      clearTimeout(timeout);
      worker.off("message", receive);
      worker.off("error", fail);
      worker.off("exit", fail);
    };
    const fail = error => { cleanup(); reject(new Error(String(error))); };
    const receive = response => {
      if (response.type === "error") { fail(response.data?.error || "Speech failed."); return; }
      if (response.type !== expected) return;
      cleanup();
      resolve(response.data);
    };
    const timeout = setTimeout(() => fail("Voice preparation timed out."), 45000);
    worker.on("message", receive);
    worker.once("error", fail);
    worker.once("exit", fail);
    worker.postMessage(message);
  });
}
const words = new Intl.Segmenter("en", {granularity:"word"});
function timing(text, offset, generated) {
  const tokens = [...words.segment(text)].filter(token => token.isWordLike);
  let cursor = 0;
  const matches = [];
  const normalized = value => value.toLowerCase().replace(/[^\p{L}\p{N}]/gu, "");
  let previous = null;
  for (let i = 0; i < generated.words.length; i++) {
    const word = normalized(generated.words[i]);
    if (!word || !Number.isFinite(generated.wtimes[i])) continue;
    const at = Math.max(0, generated.wtimes[i] / 1000);
    const candidate = tokens.slice(cursor, cursor + 4).findIndex(token => normalized(token.segment) === word);
    if (candidate < 0) {
      // Expanded forms of numbers can produce several spoken words for one token.
      if (!previous && tokens[cursor]) {
        const token = tokens[cursor];
        previous = {location:offset + token.index,length:token.segment.length,at};
        matches.push(previous);
      }
      continue;
    }
    cursor += candidate;
    const token = tokens[cursor++];
    previous = {location:offset + token.index,length:token.segment.length,at};
    matches.push(previous);
  }
  return matches;
}
try {
  await ask({type:"connect",data:{
    transformersModule:pathToFileURL(path.join(root,"offline.mjs")).href,
    model:"model",dtype:"q8",device:"cpu",styleDim:256,frameRate:40,
    audioSampleRate:24000,languages:["en-us"],voices:[],
    dictionaryPath:path.join(runtime,"dictionaries"),voicePath:path.join(root,"voices"),
    deltaStart:0,deltaEnd:0,trace:0
  }}, "ready");
  const sentences = new Intl.Segmenter("en", {granularity:"sentence"});
  let id = 0;
  for (const sentence of sentences.segment(request.text)) {
    for (const match of sentence.segment.matchAll(/.{1,200}(?:\s|$)|.{1,200}/gs)) {
      const text = match[0].trim();
      if (!text) continue;
      const offset = sentence.index + match.index + match[0].indexOf(text);
      const generated = await ask({type:"synthesize",id:++id,data:{input:[text],language:"en-us",voice,speed,audioEncoding:"wav"}}, "audio");
      await emit({audio:Buffer.from(generated.audio).toString("base64"),words:timing(text,offset,generated)});
    }
  }
} catch (error) {
  await emit({error:error.message});
  process.exitCode = 1;
} finally {
  await worker.terminate();
}
