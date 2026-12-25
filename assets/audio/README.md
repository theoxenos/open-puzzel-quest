# OATHFALL — Audio Assets

All audio in this folder is **original procedural synthesis**, generated from scratch with NumPy and encoded with ffmpeg. No samples, loops, recordings, or third-party audio were used.

- **Generator:** [`tools/audio/generate_audio.py`](../../tools/audio/generate_audio.py)
- **Music:** OGG Vorbis, stereo, 44.1 kHz — written as seamless circular loops (events, reverb tails, and drones wrap across the loop boundary).
- **SFX:** WAV, 16-bit PCM, stereo, 44.1 kHz (except `victory.ogg` / `defeat.ogg`, which are OGG Vorbis stereo, 44.1 kHz).
- **Levels:** Mastered to approximately **-3 dBFS peak** (OGG peaks measured after decode); music sits around **-17.4 to -16.7 LUFS** integrated for moderate game-mix loudness.

## Music

| File | Duration | Loop / Tempo | Description |
|---|---:|---|---|
| `music/title.ogg` | 60.00 s | 64 BPM · 16 bars · seamless | Somber, epic D-minor title theme: low drone, slow lute and bowed-string motif, distant church bells, soft choir pad, sparse solemn drums and embers. |
| `music/map.ogg` | 65.45 s | 88 BPM · 24 bars · seamless | Wandering, mysterious A-Dorian world-map loop: flowing harp arpeggios and lute melody over a warm drone, soft hand drums, gentle shaker and night air. |
| `music/battle.ogg` | 73.85 s | 104 BPM · 32 bars · seamless | Tense, driving D-minor combat loop: frame and war drums, 16th-note low-string ostinato, brass-like horn swells, a bowed melody and distant gong accents. |
| `music/boss.ogg` | 72.00 s | 120 BPM · 36 bars · seamless | Darker, heavier final-boss variant: deep tuned boss drums, minor choir pad, ominous low-horn motif, nightmarish 16th ostinato and a half-time breakdown. |

## SFX — WAV (16-bit PCM, 44.1 kHz, stereo)

| File | Duration | Description |
|---|---:|---|
| `sfx/click.wav` | 0.08 s | Subtle wooden/metal UI click with a tiny body thump and room tick. |
| `sfx/hover.wav` | 0.05 s | Very soft, rounded UI tick for hover/focus. |
| `sfx/drop.wav` | 0.35 s | Heavy stone/coin token dropping into a slot: low thump, slot knock and settling metallic clinks. |
| `sfx/match_player.wav` | 1.00 s | Bright heroic four-in-a-row chime arpeggio with sword-ring shimmer, low thump and high glints. |
| `sfx/match_enemy.wav` | 1.00 s | Dark ominous four-in-a-row tolling bells descending to a tritone, grounded by a low boom. |
| `sfx/hit.wav` | 0.40 s | Dull, meaty impact with low body thump, armor crunch and a short metallic tick. |
| `sfx/block.wav` | 0.50 s | Metallic shield clang: inharmonic ringing plate, bright impact shim and low thud. |
| `sfx/heal.wav` | 0.70 s | Warm rising add9 pad swell, ascending chime sparkles and a soft airy glissando. |
| `sfx/spell.wav` | 0.80 s | Arcane whoosh built from rising noise layers, sub swell, glissandi and crystalline sparkles. |
| `sfx/potion.wav` | 0.50 s | Glass cork pop with bottle clink, liquid blips and a sustained bubbly fizz. |
| `sfx/turn.wav` | 0.40 s | Soft page-turn swish and paper crackle with a quiet open-fifth horn cue for the player's turn. |
| `sfx/levelup.wav` | 1.20 s | Short brass fanfare in D major (D–F#–A–D) with timpani, chimes and shimmer. |
| `sfx/coin.wav` | 0.30 s | Bright coin clink with three quick metallic bounces and ringing overtones. |
| `sfx/error.wav` | 0.20 s | Muted low thud and two decaying minor-second buzz pulses for an invalid action. |

## SFX — OGG stingers (Vorbis, stereo, 44.1 kHz)

| File | Duration | Description |
|---|---:|---|
| `sfx/victory.ogg` | 3.60 s | Triumphant resolved cadence: D-major horn fanfare over a G–A–D progression, timpani, choir swells, church bell and sparkle arpeggio. |
| `sfx/defeat.ogg` | 4.00 s | Somber descending horn line over Dm–Bb–A–Dm pads and choir, tolling church bell and a final muffled funeral drum. |

## Regenerating

Requirements: Python 3 with NumPy, plus `ffmpeg`/`ffprobe` built with `libvorbis`.

```bash
# Everything (4 music loops + 16 SFX, ~5 minutes)
python3 tools/audio/generate_audio.py

# Only music / only SFX
python3 tools/audio/generate_audio.py --only music
python3 tools/audio/generate_audio.py --only sfx

# Selected assets
python3 tools/audio/generate_audio.py --only title,battle
python3 tools/audio/generate_audio.py --only click,drop,coin
```

The generator is deterministic: fixed seeds and `+bitexact` OGG encoding with a fixed Ogg serial reproduce the WAV and OGG files byte-for-byte (given the same NumPy and ffmpeg versions). Set `OATHFALL_MIX_DEBUG=1` to print a dry-bus balance report per music track, or `OATHFALL_ENCODE_DEBUG=1` to trace the OGG peak-normalization iterations.

## Synthesis notes

- **Dependency-light DSP:** all filtering, mixing, convolution-reverb send logic and normalization are implemented in NumPy; `ffmpeg` is used only for Vorbis encoding/decoding.
- **Loop seamlessness:** music is rendered into a circular buffer with circular FFT filtering and circular convolution reverb, so the last sample flows into the first without a gap or tail cut. `title` and `map` also use loop-locked periodic drones whose partials complete an integer number of cycles per loop.
- **Instruments:** modal plucked lute/harp, bowed ensemble strings (PolyBLEP saws, body EQ, bow noise), vowel-formant saw choir, low-passed warm pads, inharmonic struck bells/gongs, modal membrane drums (frame, war, boss, timpani), PolyBLEP brass-like horns, and filtered-noise shakers/embers.
- **Mastering:** gentle low-mid dip, optional presence bell, and high shelf are applied circularly before peak normalization. SFX use individual envelopes, transient layers, saturation, and short convolution reverbs.
- **Game engine note:** Godot may create adjacent `*.import` files when it scans the project; those are editor metadata, not part of the generated audio deliverables.
