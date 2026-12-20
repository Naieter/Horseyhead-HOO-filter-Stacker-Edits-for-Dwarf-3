# Horseyhead HOO filter Stacker/Edits for Dwarf 3

Siril scripts that turn DWARF 3 telephoto frames into finished images:

- **Duo-band (HO) filter** frames become two images:
  - **Natural Ha**: red/gold hydrogen-alpha nebula with a dark, neutral sky
  - **HOO bicolor**: red = Ha, green and blue = OIII (classic red/teal)
- **VIS (broadband) filter** frames become one image:
  - **Natural colour**: true-colour stars and nebula with a neutral sky

They were built on the Horsehead Nebula (Barnard 33): 124 × 60 s HO frames and 73 × 60 s VIS frames at gain 60. They work on other targets too. Duo-band suits emission nebulae. VIS suits galaxies, star clusters and reflection nebulae.

Everything runs in Siril, fully offline. **No neural networks** are used: no StarNet, no GraXpert AI and no Cosmic Clarity. Only classical tools: RBF gradient fitting, NL-Bayes denoising, Richardson-Lucy deconvolution, hyperbolic stretches and pixel math.

## Requirements

- [Siril](https://siril.org) 1.4 or newer
- For the one-command runner: Windows PowerShell (built into Windows 10/11). The `.ssf` scripts on their own work in Siril on any OS.

## Quick start (Windows)

Copy the `Astronomy` folder from the DWARF's storage, or at least the `DWARF_RAW_TELE_...` session folder(s) plus `CALI_FRAME`, side by side. Then open PowerShell in this folder and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\process_dwarf.ps1 -Source "E:\Astronomy\DWARF_RAW_TELE_Barnard 33_EXP_60_GAIN_60_2026-12-06-23-52-51-067" -Project D:\Astro\Horsehead
```

`-ExecutionPolicy Bypass` applies to this one run only. Windows blocks downloaded scripts by default.

The runner then:

1. sorts the light frames by the filter in their file names: HO frames go to `D:\Astro\Horsehead\lights_HO`, VIS frames to `lights_VIS`. It skips the frames the DWARF itself marked `failed_`;
2. copies the DWARF's own tele dark for that exposure and gain from `CALI_FRAME\dark\cam_0` to `dark\dark.fits`;
3. runs the Siril scripts below for each filter that has frames: four for HO, three for VIS.

The results land in the project folder:

| File | Use it for |
|---|---|
| `final_HOO.tif`, `final_NaturalHa.tif` | 16-bit HO masters for printing or further editing |
| `final_VIS.tif` | 16-bit VIS master |
| `final_*.png` | lossless sharing |
| `final_*.jpg` | quality-100 JPG for posting |
| `final_*.fit` | 32-bit data for re-editing in Siril |

To combine several nights, pass several folders separated by `;`. They may mix HO and VIS sessions, but must share the same exposure and gain:
`-Source "E:\Astronomy\DWARF_RAW_TELE_session1;E:\Astronomy\DWARF_RAW_TELE_session2"`

Other options:

- `-Filter HO` or `-Filter VIS` processes only that filter. The default, `Auto`, processes whatever it finds.
- `-IncludeFailed` also uses the DWARF's `failed_` frames. Siril drops the ones it can't register, but trailed frames that do register will soften the stack, so check them first.
- `-From 3` re-runs only the edits after you change a script. `-From 2` restarts at the prepare step.
- `-Dark <file>` sets the dark by hand.
- `-Siril <path to siril-cli.exe>` points at Siril if it isn't installed in the default place.

Tested end to end on the original Horsehead sessions:

- HO: 113 frames stacked; the DWARF's `failed_` frames were skipped.
- VIS: 65 frames stacked.
- Both filters in one run took about 5 minutes on a 16-thread desktop; a laptop will be slower. Logs for each step are in `<Project>\logs`.

## Using the scripts in the Siril window instead

1. Make a project folder holding `dark\dark.fits`, plus `lights_HO\` with your HO `.fits` frames and/or `lights_VIS\` with your VIS frames. Leave out `failed_*`, `stacked*` and the thumbnails.
2. In Siril, set that folder as the working directory (the house icon).
3. Run each script in order: **Scripts → Script editor → Open → Run**. Run `1_` to `4_` for HO, and `VIS_1_` to `VIS_3_` for VIS. You can also add this folder under Preferences → Scripts so the scripts show up in the Scripts menu.

From a terminal on any OS: `siril-cli -d <project folder> -s <full path to script>.ssf`

## What each step does

| Script | In → Out | Steps |
|---|---|---|
| `1_stack.ssf` | `dark\`, `lights_HO\` → `stacked_HO.fit` | Hot/cold pixel map from the dark (cosmetic correction only), debayer, 2-pass star registration cropped to the common area, sigma-clipped stack with additive+scale normalisation and FWHM weighting |
| `2_prepare.ssf` | `stacked_HO.fit` → `prepared.fit`, `Ha.fit`, `OIII.fit` | RBF background (gradient) removal, NL-Bayes denoise on the linear data, star-measured PSF + Richardson-Lucy deconvolution (10 iterations, total-variation regularised), split into Ha = red and OIII = (green + blue) / 2 |
| `3_natural_ha.ssf` | `prepared.fit` → `final_NaturalHa.*` | Unlinked auto-stretch, generalised hyperbolic stretch, saturation, second denoise, green removal, black point |
| `4_hoo.ssf` | `Ha.fit`, `OIII.fit` → `final_HOO.*` | R = Ha, G = B = OIII composition, then the same stretch / saturation / denoise / black point |
| `VIS_1_stack.ssf` | `dark\`, `lights_VIS\` → `stacked_VIS.fit` | Same calibration, registration and stacking as `1_stack` |
| `VIS_2_prepare.ssf` | `stacked_VIS.fit` → `prepared_VIS.fit` | RBF background removal, NL-Bayes denoise, Richardson-Lucy deconvolution (same settings as `2_prepare`) |
| `VIS_3_color.ssf` | `prepared_VIS.fit` → `final_VIS.*` | Unlinked auto-stretch, which brings each colour channel to the same sky level, then hyperbolic stretch, saturation, second denoise, green removal, black point |

**VIS colour balance without a plate solve.** Siril's photometric colour calibration (PCC/SPCC) needs a star catalogue, which is downloaded online unless you have installed one locally. Instead, the unlinked stretch makes the sky neutral grey and gives natural-looking star colours, and it works fully offline. If you are online and want catalogue-accurate colour, run SPCC on `prepared_VIS.fit` in the Siril window and save it over the same file. Then change `autostretch` in `VIS_3_color.ssf` to `autostretch -linked`, so the calibration is kept.

### Lessons that are baked into the order

- **Denoise before deconvolving.** Deconvolving the raw stack amplifies its noise into visible grain.
- **Remove green after the second denoise.** Before it, the green-removal step clips bright star cores to pure white, and the denoiser's hot-pixel cleanup turns those into white/green blotches around bright stars.
- **No CLAHE (local contrast).** On this data it lifted the sky to grey and brought out speckle.
- **No flats.** The DWARF's flats aren't labelled by filter. RBF background removal handles vignetting well enough for this field.

## Tuning for other targets

The stretch adapts to each image: the auto-stretch measures the sky background. These are the values worth changing:

- `autostretch -2.8 0.10`: the last number is the target sky brightness. Lower it for a darker sky.
- `ght -D=1.2`: overall stretch strength.
- `satu 0.6` / `satu 0.7` / `satu 1.0` (Natural Ha / HOO / VIS): colour saturation.
- `linstretch -BP=0.04`: black point. Raise it to crush the sky further.
- `rl -iters=10`: deconvolution strength. Lower it if bright stars get dark rings.

To reproduce the original Horsehead images exactly, use the same frame selection: all frames from the 2026-12-06 sessions, with the visibly trailed or doubled ones removed by hand. The runner's default of skipping the DWARF's `failed_` frames gives a very close result from slightly fewer frames.
