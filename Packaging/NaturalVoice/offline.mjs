import { env } from "@huggingface/transformers";
env.allowLocalModels = true;
env.allowRemoteModels = false;
env.useFSCache = false;
env.localModelPath = process.cwd() + "/";
export * from "@huggingface/transformers";
