# HearMeOut gaze model training

HearMeOut classifies where the user is looking with Core ML instead of
hand-written landmark geometry:

```
front camera ─► Vision face landmarks ─► 60×36 eye patches ─► Core ML classifier ─► smoothed GazeZone
                (EyePatchExtractor)                          (GazeClassifier)      (GazeDistributionSmoother)
```

There are two models with the same input/output shape (eye patch in, `GazeZone`
raw value out: `center`, `left`, `right`, `up`, `down`):

| Model | Trained where | With what | Used when |
| --- | --- | --- | --- |
| `GazeZoneClassifier.mlmodelc` (bundled, **currently not shipped**, see Status) | This Mac, once | Create ML `MLImageClassifier` on MPIIGaze | Before the user personalizes |
| `PersonalGazeClassifier.mlmodelc` | On the device, ~20 s | Create ML Components: `ImageFeaturePrint` + `LogisticRegressionClassifier` | After "Tune to my eyes" |

Both use Apple's built-in Scene/Image Feature Print as the backbone, so each model
only stores a small classifier (well under 1 MB). That keeps the app within the
size limit.

## Rebuilding the bundled model

```sh
# 1. Dataset (~2.1 GB). MPIIGaze is CC BY-NC-SA 4.0 — non-commercial use only.
mkdir -p ~/HearMeOutML/download && cd ~/HearMeOutML/download
curl -L -C - -o MPIIGaze.tar.gz https://datasets.d2.mpi-inf.mpg.de/MPIIGaze/MPIIGaze.tar.gz
tar -xzf MPIIGaze.tar.gz MPIIGaze/Data/Normalized

# 2. Python deps for reading the .mat files
python3 -m venv ~/HearMeOutML/venv
~/HearMeOutML/venv/bin/pip install numpy scipy pillow

# 3. Eye patches → labeled folders (run from this directory)
~/HearMeOutML/venv/bin/python -I prepare_mpiigaze.py ~/HearMeOutML/download/MPIIGaze ~/HearMeOutML/dataset

# 4. Train with Create ML
swift train_gaze_classifier.swift ~/HearMeOutML/dataset ~/HearMeOutML/GazeZoneClassifier.mlmodel

# 5. Compile for the app package (.swiftpm can't compile .mlmodel itself)
xcrun coremlcompiler compile ~/HearMeOutML/GazeZoneClassifier.mlmodel ../HearMeOut.swiftpm/Resources/
```

To ship it, add `resources: [.copy("Resources/GazeZoneClassifier.mlmodelc")]` to the
`AppModule` target in `Package.swift`.

## Status: the bundled model is NOT shipped (2026-12-30)

Results with Scene Print v2 + logistic regression, 2,500 patches per zone,
participant p14 held out:

| Run | Train | Validation | Held-out person | "Always center" baseline |
| --- | --- | --- | --- | --- |
| Hard ±10° borders | 66% | 66% | 43% | 52% |
| ±4° ambiguity band removed | 69% | 65% | 46% | 43% |

* `up` and `down` don't exist in MPIIGaze: people were always looking at a laptop
  screen. That leaves 2 `up` samples and 0 `down` samples.
* Between zones the pupil moves only about 1–2 px in a 60×36 patch, and a
  general-purpose feature print doesn't pick that up reliably.

A default that's barely better than guessing would give wrong feedback, so
`Resources/GazeZoneClassifier.mlmodelc` is not in the app. Every user starts with
"Tune to my eyes". The app picks up a bundled model automatically if one is added
(`GazeModelStore.bundledModelURL`). Ideas that would likely help:
a small CNN trained on raw pixels (PyTorch → `coremltools`), trained on gaze
**angles** (regression) rather than zones, or on MPIIFaceGaze full-face images.

## Things to know

* Create ML fails with `Failed to create CVPixelBufferPool` on 1-channel PNGs. It also
  fails when augmenting much more than about 10k images. The script writes RGB and caps
  each zone at 2,500 images. Run the compiled binary
  (`swiftc -O train_gaze_classifier.swift`) instead of `swift <script>` for speed.

* **Zone thresholds** (`YAW_LIMIT`, `PITCH_*` in `prepare_mpiigaze.py`) model a phone
  held about 30 cm away. MPIIGaze was recorded on laptops, where people were always
  looking at the screen. So the off-screen classes are learned from the edges of that
  data. The bundled model is a reasonable default, and personalization is what makes
  it accurate.
* **Eye orientation contract.** The app always classifies the image-left eye unflipped
  and the other eye flipped, then swaps that eye's left/right result. The preparation
  script mirrors this so the labels line up. The details are in the
  `prepare_mpiigaze.py` docstring and in `EyePatchExtractor.swift`.
* Don't add flip augmentation. Flipping an eye swaps left and right.
