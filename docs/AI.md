# On-device AI

enzimOS Mobile runs AI models on the phone with the same local inference service as enzimOS's
desktop (`enzimos-inference-service`, unchanged), so what works there works here with the same
requests. Nothing leaves the phone; nothing is stored.

## What uses it

- **Voice typing**: the microphone in the keyboard's suggestion strip (Settings → Keyboard →
  Voice typing). Tap it and speak; the take ends with a tap on ✓, or by itself a second and a half
  after you stop speaking (the desktop's hands-free Dictation), and the words are typed where the
  keyboard types. Whisper base (multilingual, the language is detected) recognises it. Not offered
  in password fields; closing the keyboard drops the take.

## How it fits together

| Piece | Where | What |
|---|---|---|
| `enzui-mobile-ai` | package | the service, its runtimes and Whisper base |
| `enzimos-inference` | `/usr/bin` | the desktop's service, cross-built (`tools/ai/build_service.sh`; `enzimos-platform` gets a two-line portability patch for aarch64, `tools/ai/enzimos-platform-aarch64.patch`) |
| runtimes | `/usr/lib/enzimos-inference/{speech,cpu,vulkan}` | whisper.cpp's `whisper-cli`, llama.cpp's `llama-server` for the CPU and with ggml's Vulkan backend (`tools/ai/build_runtimes.sh`, the desktop's revisions) |
| models | `/usr/share/enzimos/models` | `whisper-base.bin` and `models.tsv`, which the service's first start adopts (`enzimos-inference-models setup`) |
| microphone | phone service | `Microphone.OpenStreamWithMode(16000, 1, "voice")`: Android's microphone with its noise suppression and automatic gain, only while a take runs |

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

- The `org.enzimos.AI1` D-Bus API for apps (the desktop's broker, consent and quotas): apps can't
  ask the service themselves yet; only the shell does.
- Text features with a small language model (summaries, smart replies): `llama-server` is
  installed, no text model is shipped (a 0.5–1.5 B model is 0.4–1 GB).
- Choosing another speech model (Parakeet, Moonshine: sherpa-onnx isn't built for phones yet).
