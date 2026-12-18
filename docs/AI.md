# On-device AI

enzimOS Mobile runs AI models on the phone with the same local inference service as enzimOS's
desktop (`enzimos-inference-service`, unchanged), so what works there works here with the same
requests. Nothing leaves the phone; nothing is stored.

## What uses it

- **Voice typing**: the microphone in the keyboard's suggestion strip (Settings → Keyboard →
  Voice typing). Tap it and speak. In English the words appear in the strip as you say them (the
  desktop's word-by-word Dictation: Kroko's streaming Zipformer); the take ends with a tap on ✓, or
  by itself when you stop speaking for about a second (in a noisy room: when the words stop for
  2.5 s), and the text is typed where the keyboard types. In other languages Whisper base
  (multilingual) recognises the take after it ends, in the keyboard's language. Not offered in password fields; ✗ or closing the keyboard drops the take.

- **Writing tools and Ask** (Settings → AI, off until chosen): on the phone with a downloaded
  Qwen2.5 1.5B (the service's `llama-server`; several seconds per answer on an 865), or through any
  OpenAI-compatible provider. The keyboard's writing tools rewrite or translate the text before the
  cursor; search's *Ask* answers a question.

- **Transcribe**: in the share sheet, for a recording or a voice message (an Android app's share
  menu → enzUI → Transcribe): its first minute as text, to copy or share on.

## Measured (Snapdragon 865, the service's two fast cores)

| What | Result |
|---|---|
| Kroko streaming (English), 11 s of speech | words on screen as they are spoken; the text typed about 2.3 s after the speaking stops (1.2 s of quiet ends the take, the recogniser finishes the last words); 4 threads, greedy search: 5× faster than real time, 260 MB resident, no CPU while idle |
| Whisper base, 11 s of speech, language given | 3.8 s (7.0 s when it has to detect the language) |
| Qwen2.5 0.5B Q4_K_M, a short reply | 1.1–1.8 s, 35 tokens/s, 670 MB; replies often off |
| Qwen2.5 1.5B Q4_K_M, a short reply | 7–11 s, 1.3 GB; still mediocre |
| llama.cpp on Turnip (Adreno 650), 1.5B | prompt 30 tokens/s, generation 1.3 tokens/s: the CPU is faster |

The keyboard passes its language, so voice typing skips Whisper's language detection, and the
phone's launcher decodes greedily (one beam). No text model ships: on this class of phone the
small ones aren't good enough for replies and the bigger ones too slow.

## How it fits together

| Piece | Where | What |
|---|---|---|
| `enzimos-mobile-ai` | package | the service, its runtimes, Whisper base and the streaming recogniser |
| `enzimos-mobile-ai-kroko` | package | the streaming recogniser's models: Kroko Community 64-L English (Banafo, CC BY-SA) and Silero VAD (MIT), 156 MB, rarely changed |
| `enzimos-streaming-speech` | `/usr/lib/enzimos-inference/streaming-speech` | the desktop's resident streaming worker (sherpa-onnx v2.0.3's prebuilt aarch64 C API and onnxruntime), cross-built by `tools/ai/build_streaming.sh` with `tools/ai/streaming-speech-mobile.patch`: the microphone comes with the request (`SCM_RIGHTS`; the phone has no PipeWire), no systemd, `ENZ_SPEECH_THREADS` / `ENZ_SPEECH_DECODING` |
| `enzimos-inference` | `/usr/bin` | the desktop's service, cross-built (`tools/ai/build_service.sh`; `enzimos-platform` gets a two-line portability patch for aarch64, `tools/ai/enzimos-platform-aarch64.patch`) |
| runtimes | `/usr/lib/enzimos-inference/{speech,cpu,vulkan}` | whisper.cpp's `whisper-cli`, llama.cpp's `llama-server` for the CPU and with ggml's Vulkan backend (`tools/ai/build_runtimes.sh`, the desktop's revisions) |
| models | `/usr/share/enzimos/models` | `whisper-base.bin` and `models.tsv`, which the service's first start adopts (`enzimos-inference-models setup`) |
| microphone | phone service | `Microphone.OpenStreamWithMode(16000, 1, "voice")`: Android's microphone with its noise suppression and automatic gain, only while a take runs |

The shell starts the streaming worker when the keyboard first opens (as root, its socket in
`/tmp/enzimos-streaming-speech/service.sock`, 4 threads, greedy search), so its model is loaded by
the first tap on the microphone; until then, a take goes to Whisper. A take is the desktop's
protocol: a manual request (`m`, 60 s) with the microphone's pipe, `partial` lines while it hears,
`f` to finish, then `final`.

The shell starts the service the first time something needs it (as root, its socket in
`/tmp/enzimos-inference/service.sock`, mode 0700) and talks to it as the desktop's Dictation does
(`POST /v1/audio/transcriptions`, a 16 kHz mono WAV). The service runs each job in a worker on the
phone's fast cores at low priority, unloads idle models and refuses work when memory is short.

## Other phones

- **CPU**: every program is built twice, for ARMv8.0 (any 64-bit phone) and for ARMv8.2 with dotprod
  and fp16 (most phones since 2018, several times faster); a launcher in the program's name picks
  the one the CPU can run (`asimddp` in `/proc/cpuinfo`). Each build is one file with ggml inside:
  no per-phone tuning, no libraries to match.
- **GPU**: llama.cpp's Vulkan build runs on any Vulkan driver the phone has in the Linux system —
  Turnip on Adreno, the phone's own driver through Venus elsewhere (`installer/gpu`). The service
  uses it only where it measured it faster than the CPU (its calibration receipts); unmeasured, it
  stays on the CPU. Speech stays on the CPU: Whisper base is real-time there already.
- **NPU**: phones' NPUs are reachable only through vendor stacks on Android's side (Qualcomm's
  QNN, MediaTek's NeuroPilot), not from the Linux system; nothing uses them yet.

## Not yet

- The `dev.enzim.AI1` D-Bus API for apps (the desktop's broker, consent and quotas): apps can't
  ask the service themselves yet; only the shell does.
- Text features with a small language model (summaries, smart replies): `llama-server` is
  installed and works (`enzimos-inference-models add <file.gguf>`), but no model ships (see the
  measurements above); phones with 12 GB or a faster GPU path may do better.
- The DSP (Qualcomm's Hexagon): the 865 has SNPE and the DSP's RPC library in Android's vendor
  partition and `/dev/adsprpc-smd`, but they are Android libraries (a helper on Android's side would
  run them and talk to the service), models would need converting and quantising to 8 bits, and
  only Qualcomm phones (one build per DSP generation) gain; QNN's HTP backend and Genie need a
  Snapdragon 888 or newer. Speech is already faster than real time on the CPU, so the gain is
  battery and a free CPU. Worth it for an always-listening feature (a wake word) or a bigger Whisper;
  first a test: Whisper's encoder through SNPE on the DSP, against the CPU.
- Word by word in other languages (Kroko's community models are English; others would need their
  own streaming models).
