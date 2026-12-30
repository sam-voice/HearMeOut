"""Turn MPIIGaze's normalized eye images into a Create ML image-classifier
folder layout: <out>/{train,test}/<zone>/<file>.png

Zones (labels must match GazeZone.rawValue in the app):
    center  - looking at the screen / camera
    left, right, up, down - looking past that edge (from the user's view)

Orientation contract with the app (see EyePatchExtractor.swift):
  * The app's camera frames are mirrored (selfie view).
  * The app's canonical patch is the eye on the image's left, unflipped —
    that's the user's LEFT eye, seen mirrored. MPIIGaze is unmirrored, so
    left-eye images are flipped here, label unchanged.
  * The app flips the other (right) eye and swaps its left/right answer.
    Flipping the already-mirrored right eye gives an unmirrored right eye,
    so MPIIGaze right-eye images are kept as-is and their label mirrored.

Usage:
    python3 -I prepare_mpiigaze.py <MPIIGaze root containing Data/Normalized> <out dir>
"""

import math
import os
import random
import sys

import numpy as np
import scipy.io
from PIL import Image

# Screen geometry for a phone held ~30 cm away with the camera above the
# screen: the screen spans roughly ±10° sideways and 0…-28° downward.
YAW_LIMIT = 10.0
PITCH_UP_LIMIT = 3.0
PITCH_DOWN_LIMIT = -28.0

TEST_PARTICIPANTS = {"p14"}  # held out to measure generalization to a new person
MAX_PER_ZONE = 2500          # balanced classes; Create ML's augmentation
                             # runs out of pixel buffers on much larger sets
MIN_PER_ZONE = 500           # below this a zone is dropped from the bundled model
AMBIGUITY_MARGIN = 4.0       # degrees around YAW_LIMIT left unlabeled
SEED = 7


def angles(gaze):
    """Gaze vector (normalized camera coords: x right, y down, z forward)
    -> (yaw toward the user's left, pitch up) in degrees."""
    x, y, z = gaze / np.linalg.norm(gaze)
    yaw = math.degrees(math.atan2(x, -z))  # +x is image right = user's left
    pitch = math.degrees(math.asin(-y))
    return yaw, pitch


def zone(yaw, pitch):
    """Zone label, or None for gaze too close to a zone border to label
    reliably — eyes at 9° and 11° look nearly identical, and keeping both
    sides of the border only teaches the model noise."""
    if abs(abs(yaw) - YAW_LIMIT) < AMBIGUITY_MARGIN:
        return None
    off_yaw = max(abs(yaw) - YAW_LIMIT, 0)
    off_up = max(pitch - PITCH_UP_LIMIT, 0)
    off_down = max(PITCH_DOWN_LIMIT - pitch, 0)
    if off_yaw == 0 and off_up == 0 and off_down == 0:
        return "center"
    # Whichever edge the gaze is furthest past wins.
    best = max((off_yaw, "h"), (off_up, "up"), (off_down, "down"))[1]
    if best == "h":
        return "left" if yaw > 0 else "right"
    return best


MIRROR = {"left": "right", "right": "left"}


def samples(root):
    normalized = os.path.join(root, "Data", "Normalized")
    for participant in sorted(os.listdir(normalized)):
        folder = os.path.join(normalized, participant)
        if not os.path.isdir(folder):
            continue
        for day in sorted(f for f in os.listdir(folder) if f.endswith(".mat")):
            mat = scipy.io.loadmat(os.path.join(folder, day), struct_as_record=False, squeeze_me=True)
            data = mat["data"]
            for eye_name in ("left", "right"):
                eye = getattr(data, eye_name)
                # A day with a single sample squeezes to one (36, 60) image.
                images = eye.image[None] if eye.image.ndim == 2 else eye.image
                gazes = np.atleast_2d(eye.gaze)
                for index, (image, gaze) in enumerate(zip(images, gazes)):
                    yaw, pitch = angles(gaze)
                    label = zone(yaw, pitch)
                    if label is None:
                        continue
                    if eye_name == "left":
                        image = image[:, ::-1]
                    else:
                        label = MIRROR.get(label, label)
                    name = f"{participant}_{day[:-4]}_{eye_name}_{index}.png"
                    yield participant, label, name, image


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    root, out = sys.argv[1], sys.argv[2]
    random.seed(SEED)

    buckets = {}
    for participant, label, name, image in samples(root):
        split = "test" if participant in TEST_PARTICIPANTS else "train"
        buckets.setdefault((split, label), []).append((name, image))

    # MPIIGaze was recorded on laptops, so people almost never looked far
    # above or below the screen: up/down get a handful of samples at most.
    # Skip zones too small to learn; the app covers them with head pitch and
    # the on-device personal model.
    all_labels = {label for _, label in buckets}
    skipped = {label for label in all_labels if len(buckets.get(("train", label), [])) < MIN_PER_ZONE}
    for label in sorted(skipped):
        print(f"skipping zone '{label}': only {len(buckets.get(('train', label), []))} training samples")

    for (split, label), items in sorted(buckets.items()):
        if label in skipped:
            continue
        random.shuffle(items)
        limit = MAX_PER_ZONE if split == "train" else MAX_PER_ZONE // 5
        folder = os.path.join(out, split, label)
        os.makedirs(folder, exist_ok=True)
        for name, image in items[:limit]:
            # Saved as RGB: Create ML's feature extractor fails on 1-channel
            # PNGs ("Failed to create CVPixelBufferPool").
            gray = Image.fromarray(np.ascontiguousarray(image).astype(np.uint8))
            gray.convert("RGB").save(os.path.join(folder, name))
        print(f"{split:5s} {label:6s} available={len(items):6d} written={min(len(items), limit)}")


if __name__ == "__main__":
    main()
