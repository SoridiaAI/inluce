# Inluce

**Intelligence, on your machine. Built with Luce. Made by Soridia.**

Inluce v0.1.0 is a local LLM inference engine for GGUF models. It is written in Luce and compiles to one native x86-64 binary.

- One native binary, 2,222,336 bytes (2.12 MiB). Linux x86-64 is the first target available in v0.1.0.
- Links only `libc.so.6` and `libm.so.6`. No `TEXTREL`. No network symbols. Runs fully offline.
- `luce audit ./inluce` and `luce audit --source src`: PASS.
- MIT license.

## Models

- GGUF v2 and v3, loaded with mmap.
- Tensor types: `F32`, `F16`, `Q4_0`, `Q5_0`, `Q8_0`, `Q4_K`, `Q6_K`.
- Architectures: Llama-style models (tested: SmolLM2-135M Q8_0, Qwen2.5-0.5B Q4_K_M). Qwen2/Qwen3 use NeoX RoPE and QKV biases.
- Tokenizer: GPT-2 byte-level BPE. Chat templates detected from GGUF metadata: ChatML, Llama 3, Mistral, or raw.
- Compute runs on the CPU (x86-64 SIMD, multi-core). `--device cuda` and `--device vulkan` only check for a GPU driver and stop with an error. There is no GPU inference in v0.1.0.

## Commands

```sh
inluce info model.gguf
inluce run model.gguf --chat --prompt "What is a compiler?" --max-tokens 40
inluce chat model.gguf
inluce agents model.gguf --suffixes "What is a compiler?|What is Linux?|What is RAM?"
inluce bench model.gguf --cache-dir ./cache
```

- `info`: architecture, tensor types, chat template, estimated RAM.
- `run`: one prompt, then generation until EOS or `--max-tokens`.
- `chat`: multi-turn chat, reuses the KV cache between turns.
- `agents`: computes a shared prefix once, then answers each suffix.
- `bench`: load time, prefill, warm disk cache, decode speed, peak RSS.
- `--cache-dir DIR`: saves the prompt KV state to disk. The next run with the same prompt reloads it in a few ms and gives the same output.
- Sampling: `--temp`, `--top-k`, `--top-p`, `--repeat-penalty`, `--seed`. Context: `--ctx`.
- Thread count: set `LUCE_THREADS=N`. The `--threads` option is accepted but has no effect in v0.1.0.

## Benchmarks

Measured on 27 Dec 2026 with this v0.1.0 build (compiled with Luce v0.2.0), on an 8-core Intel Xeon x86-64 Linux CPU, 15 GiB RAM, CPU only. Median of 3 runs of `inluce bench`. The machine was shared, so numbers vary between runs.

| Model | Load | Prefill (32 tokens) | Warm `--cache-dir` | Decode |
|---|---:|---:|---:|---:|
| SmolLM2-135M-Instruct Q8_0 | 47.17 ms | 32.25 tok/s | 4.21 ms | 20.08 tok/s |
| Qwen2.5-0.5B-Instruct Q4_K_M | 173.70 ms | 5.74 tok/s | 3.68 ms | 4.46 tok/s |

Peak RSS during `bench`: 157.9 MB (SmolLM2-135M), 413.4 MB (Qwen2.5-0.5B).

`inluce run` with `--cache-dir`, same prompt: cache hit in 5.40 ms (SmolLM2-135M) and 3.34 ms (Qwen2.5-0.5B). Output text identical to the run without cache.

## Install

Download `inluce-0.1.0-linux-x86_64.tar.gz` from the release, then:

```sh
tar -xzf inluce-0.1.0-linux-x86_64.tar.gz
cd inluce-0.1.0-linux-x86_64
./install.sh
```

`install.sh` copies `inluce` to `~/.local/bin`. Set `PREFIX` to install elsewhere.

## Build from source

Requires Luce v0.2.0.

```sh
luce build inluce.main --release --opt 3 -o inluce
luce audit ./inluce
luce audit --source src
```

## License

MIT License. Copyright (c) 2026 Soridia.
