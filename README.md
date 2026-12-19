# Horseyhead HOO filter Stacker/Edits for Dwarf 3

Siril scripts that turn DWARF 3 telephoto frames shot through the **duo-band (HO) filter** into two finished images:

- **Natural Ha**: red/gold hydrogen-alpha nebula with a dark, neutral sky
- **HOO bicolor**: red = Ha, green and blue = OIII (classic red/teal)

They were built on the Horsehead Nebula (Barnard 33), 124 × 60 s at gain 60. They work on other duo-band targets too.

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

1. copies the HO light frames into `D:\Astro\Horsehead\lights_HO`, skipping the frames the DWARF itself marked `failed_`;
2. copies the DWARF's own tele dark for that exposure and gain from `CALI_FRAME\dark\cam_0` to `dark\dark.fits`;
3. runs the four Siril scripts below in order.

The results land in the project folder:

| File | Use it for |
|---|---|
| `final_HOO.tif`, `final_NaturalHa.tif` | 16-bit masters for printing or further editing |
| `final_*.png` | lossless sharing |
| `final_*.jpg` | quality-100 JPG for posting |
| `final_*.fit` | 32-bit data for re-editing in Siril |

To combine several nights, pass several folders separated by `;`. They must share the same exposure and gain:
`-Source "E:\Astronomy\DWARF_RAW_TELE_session1;E:\Astronomy\DWARF_RAW_TELE_session2"`

Other options:

- `-IncludeFailed` also uses the DWARF's `failed_` frames. Siril drops the ones it can't register, but trailed frames that do register will soften the stack, so check them first.
- `-From 3` re-runs only the edits after you change a script.
- `-Dark <file>` sets the dark by hand.
- `-Siril <path to siril-cli.exe>` points at Siril if it isn't installed in the default place.

Tested end to end on the original Horsehead sessions: 189 frames in, 70 `failed_` skipped and 113 stacked. It took about 3 minutes on a 16-thread desktop; a laptop will be slower. Logs for each step are in `<Project>\logs`.

## Using the scripts in the Siril window instead

1. Make a project folder holding `dark\dark.fits` and `lights_HO\` with your HO `.fits` frames. Leave out `failed_*`, `stacked*` and the thumbnails.
2. In Siril, set that folder as the working directory (the house icon).
3. Run each script in order: **Scripts → Script editor → Open → Run**. You can also add this folder under Preferences → Scripts so the scripts show up in the Scripts menu.

From a terminal on any OS: `siril-cli -d <project folder> -s <full path to script>.ssf`

## What each step does

| Script | In → Out | Steps |
|---|---|---|
| `1_stack.ssf` | `dark\`, `lights_HO\` → `stacked_HO.fit` | Hot/cold pixel map from the dark (cosmetic correction only), debayer, 2-pass star registration cropped to the common area, sigma-clipped stack with additive+scale normalisation and FWHM weighting |
| `2_prepare.ssf` | `stacked_HO.fit` → `prepared.fit`, `Ha.fit`, `OIII.fit` | RBF background (gradient) removal, NL-Bayes denoise on the linear data, star-measured PSF + Richardson-Lucy deconvolution (10 iterations, total-variation regularised), split into Ha = red and OIII = (green + blue) / 2 |
| `3_natural_ha.ssf` | `prepared.fit` → `final_NaturalHa.*` | Unlinked auto-stretch, generalised hyperbolic stretch, saturation, second denoise, green removal, black point |
| `4_hoo.ssf` | `Ha.fit`, `OIII.fit` → `final_HOO.*` | R = Ha, G = B = OIII composition, then the same stretch / saturation / denoise / black point |

### Lessons that are baked into the order

- **Denoise before deconvolving.** Deconvolving the raw stack amplifies its noise into visible grain.
- **Remove green after the second denoise.** Before it, the green-removal step clips bright star cores to pure white, and the denoiser's hot-pixel cleanup turns those into white/green blotches around bright stars.
- **No CLAHE (local contrast).** On this data it lifted the sky to grey and brought out speckle.
- **No flats.** The DWARF's flats aren't labelled by filter. RBF background removal handles vignetting well enough for this field.

## Tuning for other targets

The stretch adapts to each image: the auto-stretch measures the sky background. These are the values worth changing:

- `autostretch -2.8 0.10`: the last number is the target sky brightness. Lower it for a darker sky.
- `ght -D=1.2`: overall stretch strength.
- `satu 0.6` / `satu 0.7`: colour saturation.
- `linstretch -BP=0.04`: black point. Raise it to crush the sky further.
- `rl -iters=10`: deconvolution strength. Lower it if bright stars get dark rings.

To reproduce the original Horsehead images exactly, use the same frame selection: all HO frames from the 2026-12-06 sessions, with the visibly trailed or doubled ones removed by hand. The runner's default of skipping the DWARF's `failed_` frames gives a very close result from slightly fewer frames.
