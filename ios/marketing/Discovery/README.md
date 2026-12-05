# Make your sound

Hold a pitched sticker on the staff. Tap a choice to hear it. Done returns to the staff. Use for next notes applies the current choices only to future placements of that instrument. Reset next notes clears that preference. Opening another project or starting a new song clears all placement preferences.

The three projects here are owner-review pieces outside the bundled library. Import them through the existing parent-protected project importer.

## Sound and compatibility

The nine rows still correspond to MIDI 77, 76, 74, 72, 71, 69, 67, 65 and 64. One sticker occupies each step and row. Different rows can sound together, and a sustained note can ring across later attacks. Dragging onto an occupied cell leaves both notes in place.

Low and High shift one octave. Lower and Higher shift one semitone. The instrument bank retains the bass guitar's two-octave-down register, the cello's octave-down register and the music box's octave-up register. Near register boundaries Pluki selects a nearby multisample. Derived extension takes cover the exposed edges of flute, trumpet, xylophone, bells, guitar, harp, electric piano, saxophone, music box and ukulele.

Normal uses the existing attack and release. Explicit gates last half a beat or two beats, followed by a brief release. Bowed strings, winds and the two synth patches sustain using crossfaded, phase-matched windows after the attack. Struck and plucked sounds ring until their gate or the natural end of the recording. Drums, individual percussion, Animals and Fun keep their original sounds. Song loops finish their tails before restarting, as in Build 39.

Project export uses version 1 for ordinary songs and version 2 for expressive songs. Version 2 retains each note's optional octave, semitone and duration. Invalid enum values, unsupported versions, duplicate cells and settings on one-shots are rejected on project import. The existing import-copy behavior creates fresh local note IDs while retaining their musical properties. Undo and redo operate on the original notes within a composition.

Octave, Fine-tune and Duration audio comparisons each use one violin on the A row at 100 BPM. The three attacks are at 0, 2.4 and 4.8 seconds, in panel order.
