# Iron Coast Triathlon • audio bible

Keep the rhythm audible above the coast. Start audio on the Start gesture. Leave room for the next beat by keeping timing cues under 150 ms. Give every actionable sound a [visible equivalent](../../ui/spec.md).

| Event | Procedural recipe | Target RMS dBFS |
|---|---|---:|
| Countdown and GO | Three 440 Hz sine pips, 880 Hz downbeat | −18 |
| Swim | Filtered noise wash, short splash on stroke | −24 loop, −20 splash |
| Bike | Speed-scaled freewheel impulses over band-limited wind | −24 loop |
| Run | Alternating low thump and high grit at 2 Hz | −21 |
| Rhythm and QTE | 660 Hz tick, Perfect adds octave, Good soft single ping, Miss muted 160 Hz knock | −18 |
| Draft ready and release | Rising two-note cue then swept noise | −19 |
| Pickup and kick | Bright bell, ascending three-note burst respectively | −18 |
| Z5 and Bonk | Soft paired pulse once per second, falling tone on exhaustion | −22 |
| Finish | Major triad resolves over surf | −17 |

Route loops to BGM and cues to SFX, both into Master. Start loops at −9 dB bus trim and effects at −6 dB before user gain. Crossfade stage beds over 250 ms. Duck beds by 6 dB during transitions. Limit concurrent effects to six, dropping distant rivals first. Prioritize player timing and avoid doubled contact and rhythm transients. Pause playback and resume at the same tick. Stop old voices on retry. Schedule from race events, never grade from audio playback. Mute at zero gain. Check the busiest overlap for clipping with the master limiter active.

## Reproducible delivery

- From repository root run `python3 audio/scripts/<id>.py`. Use fixed sample counts, explicit per-clip RNG seeds, stable oscillator phases, deterministic envelopes and no external samples. Derive paths from the script. Fade one-shot endpoints over 5 ms and crossfade loop seams before normalization.
- Render at 44100 Hz, signed 16-bit little-endian PCM WAV, mono effects and mono or stereo beds. Remove DC, set RMS, tame transients and quantize once. Write audio/exports/<id>.wav and copy byte-identically to game/assets/audio/<id>.wav. Rebuild and compare hashes.
- Measure decoded samples divided by 32768 across all channels and frames including tails. Peak = 20 log10(max absolute sample), RMS = 10 log10(mean square). Every file requires **peak < −1.0 dBFS** and **−26 ≤ RMS ≤ −12 dBFS**. Aim for −2 dBFS peak or lower. Reject silence, clipping or out-of-range levels. Reshape the envelope if both limits cannot be met by gain alone.
- Record id, script, seed, export, game copy, frames, channels, loop boundaries in samples, bus, peak_dbfs and rms_dbfs in audio/manifest.yaml under clips. Run `smitharness-tool audio-verify --repo .` and inspect clipping and loudness reports. LUFS is supplementary. Audition loop seams, pause and browser unlock in the Web build.

## Race playback

AudioManager starts Swim and the first pip synchronously when Start creates a countdown. The three PCM imports use forward loops from sample zero to the exclusive frame counts in the manifest. Both music players and the six reusable effects voices use Godot stream mixing so the Master hard limiter applies on Web too.

Player stage signals duck the current bed in T1 and T2. Bike and Run fade in linearly over 250 ms as the ducked bed fades out. Player judgments supply Swim Perfect and transition hit or miss cues. After each simulation step, Swim and Run contacts follow their leg periods, draft engagement triggers the whoosh, slingshot and final kick share the boost cue, and exhaustion triggers one warning per Bonk. Finish stops the race mix and plays the fanfare. Pause retains stream positions and fade progress. A new attempt clears prior voices and edge history.
