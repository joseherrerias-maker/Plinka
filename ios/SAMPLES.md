# Pluki release sample arrangements

These built-in projects are editable arrangements using Pluki's own playback engine and existing credited sound assets. They do not embed commercial song recordings. Existing saved copies remain unchanged; stable sample IDs and titles are retained.

| Sample | Sheet | Arrangement |
| --- | --- | --- |
| Twinkle, Twinkle, Little Star | 12 measures | Complete A–B–A melody, piano and bells, sparse guitar accents |
| Frère Jacques | 16 measures | Two complete passes, flute then xylophone; the final phrase's low dominant is raised an octave to fit the staff |
| Ode to Joy | 16 measures | Opening theme and answer repeated with an instrument variation; not the complete symphonic work |
| Old MacDonald | 24 measures | Two refrain/break/refrain verses, with cow then chicken call-and-response breaks |
| Pluki Pop | 16 measures | Original A–B–A–A arrangement with a xylophone section and light drums |
| Animal Parade | 18 measures | Original alternating phrases, six animal sounds, and a four-note bell ending |

One measure is eight half-beat steps. Samples play once by default; listeners may enable Loop. Sheet length is editing space; audio ends naturally after the final note's sound decays. Existing sounds do not implement arbitrary sustained-note lengths: timing here describes note onsets and spacing.

Checks cover pitch/time bounds, distinct note IDs, no overlapping editable cells, JSON round trips including length, and saved-copy independence. Listening on a physical device is still required before release. Baby Shark and modern pop-song compositions are not included.

## Musical challenges in 2.0.2 (Build 51)

Starting in Build 52, Sample Songs opens directly on the original 18 songs, beginning with Pluki Theme. The six optional musical challenges follow Sidewalk Stereo, starting with Pluki’s Space Adventure. Each prompt also appears in the song menu while editing the sample draft. There is no score or progress tracking. Saving a copy leaves the original available to play again.

| Sample | Steps | Try it |
| --- | --- | --- |
| Pluki’s Space Adventure | 184 | Raise the third robot sticker in the reply |
| Swan Lake | 64 | Lower the opening high piano note |
| Turkish March | 128 | Clap at 120 BPM and return to 160 |
| Clair de Lune | 72 | Add a bell in a gap |
| Flight of the Bumblebee | 190 | Spot the first xylophone sticker |
| Moonlight Sonata | 54 | Tap on the first piano note of each group of three |

On iPhone and iPad, preview and stop each song, open the project, check the menu reminder, edit, save a copy, and reopen the original. Check portrait and landscape. Project files use the existing instrument bank and song format.

## Four additions in 2.0.1 (Build 50)

These projects follow Pluki Theme and Frère Jacques in Sample Songs. Each uses an instrument or animal from the arrangement as its cover. Children can change the notes and save a separate copy.

| Sample | Steps | Arrangement |
| --- | --- | --- |
| Frog Hop | 96 | Original xylophone and piano calls with frog replies, ukulele and claps |
| Jingle Bells | 128 | James Lord Pierpont’s refrain arranged for piano and xylophone with bells, guitar and tambourine |
| Mary Had a Little Lamb | 64 | Traditional melody passed from flute to piano over harp |
| Sleepy Moon | 48 | Original music box and harp lullaby in triple time |

## Musical Showcase (Build 43)

The catalog appends Pluki’s Little Orchestra, Pluki Rocks!, Rainbow Dance, Chicken Groove, Robot Party, Für Elise and Sidewalk Stereo to the seven existing entries, including Pluki Theme. The files in `Plinka/Showcase` are the owner-approved editable projects. Sample Songs uses the regular project decoder, preview player and editor. Each new cover comes from the most-used instrument.

Für Elise uses the opening section of Beethoven’s WoO 59. The score is the public-domain Breitkopf & Härtel edition typeset by Stelios Samelis. [Mutopia score](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=931)
