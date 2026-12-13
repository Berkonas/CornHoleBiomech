<div align="center">

# 🎯 Cornhole Biomechanics Lab

**Turn a phone video of a cornhole throw into release physics, body mechanics and coaching evidence, measured on your own Mac.**

[![Tests](https://github.com/Berkonas/CornHoleBiomech/actions/workflows/tests.yml/badge.svg)](https://github.com/Berkonas/CornHoleBiomech/actions/workflows/tests.yml)
![Python 3.11 | 3.12](https://img.shields.io/badge/python-3.11%20%7C%203.12-3776AB?logo=python&logoColor=white)
![Swift 6.2](https://img.shields.io/badge/swift-6.2-F05138?logo=swift&logoColor=white)
![macOS 15+](https://img.shields.io/badge/macOS-15%2B-000000?logo=apple&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

[How it works](#how-it-works) · [Quick start](#quick-start) · [What it measures](#what-it-measures) · [Validation](#how-trustworthy-is-it) · [Docs](#documentation)

</div>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/athlete-summary-dark.png">
  <img alt="Athlete summary: scoring tiles, coach focus and a sortable throw-by-throw comparison" src="docs/images/athlete-summary.png">
</picture>

A native macOS app with a Python science engine, built for **Biomechanics of Human Movement (Fall 2026), Project 1** at Vanderbilt. Coaches import throw videos. The app tracks the athlete's body and the bag automatically, then links **body → release → flight → outcome**. Every number carries its uncertainty and a reliability grade, and the app never fills a missing value with a guess.

> [!NOTE]
> This is a course research prototype, not a validated clinical or coaching system. Body and flight measurements from the side camera are **projected 2D**. An optional front camera adds board-plane left/right measurements and frontal-plane body observations; this is not full 3D motion capture. See [limitations](#limitations).

---

## Highlights

| | |
|---|---|
| 🦴 **Automatic body tracking** | Sports2D / RTMPose (HALPE-26) with manual correction, confidence masking and a zero-phase 6 Hz Butterworth filter. |
| 🥏 **Physics-gated bag tracking** | Motion candidates are accepted only if they fit a parabola whose downward acceleration is *g*. No training data needed. |
| 📐 **Metric scale from gravity** | The bag's own fall calibrates pixels per metre. A meter stick in the throwing plane also works. |
| 🎯 **Release → landing model** | Drag-free flight to a regulation board gives the hole window, landing sensitivity and a per-throw verdict. |
| 📊 **Evidence, not scores** | Scored-vs-missed differences are reported only when there are ≥ 5 throws per group, Cliff's δ ≥ 0.474 and the difference exceeds measurement noise. |
| 🎥 **Two-camera takes** | Import paired side/front recordings, synchronize from sound, split throws, and review both views with board-plane landing results. |
| 🔒 **Local analysis, private data** | All analysis runs on the Mac. The app never uploads recordings, and athlete recordings and libraries are kept out of this repository. |

## Screenshots

<table>
<tr>
<td width="50%"><img alt="Per-throw report with verdict, animated replay and release values" src="docs/images/throw-report.png"></td>
<td width="50%"><img alt="Launch Lab: interactive drag-free flight model with a success map and sensitivities" src="docs/images/launch-lab.png"></td>
</tr>
<tr>
<td><b>Throw report</b>: a plain-language verdict, stick-figure replay synced to measured events, and release speed, angle and height with uncertainty.</td>
<td><b>Launch Lab</b>: change speed, angle and height to see where a bag lands, and how forgiving each release is.</td>
</tr>
</table>

<img alt="Release map: each throw placed on a hole / board / off map of release speed vs angle" src="docs/images/release-map.png">

## How it works

```mermaid
flowchart LR
    V["🎥 Side-camera video<br/>~60 fps · 1080p"] --> S["Camera stabilisation<br/>ORB + RANSAC → ECC"]
    S --> P["Pose<br/>Sports2D / RTMPose"]
    S --> B["Bag tracking<br/>3-frame differencing →<br/>physics-gated parabola →<br/>Kalman / RTS smoother"]
    S --> BD["Board & scale<br/>PnP homography ·<br/>gravity-calibrated px/m"]
    P --> E["Events<br/>backswing · peak wrist speed ·<br/>release · first contact"]
    B --> E
    BD --> E
    E --> K["Per-throw metrics<br/>joint angles · wrist speed · tempo<br/>release speed/angle/height ± SE"]
    K --> A["Athlete analysis<br/>PPR · In/On/Off · Cliff's δ ·<br/>Spearman ρ + bootstrap CI"]
    A --> APP["🖥️ Coach app<br/>SwiftUI"]
```

The **SwiftUI app** (`app/`) manages athletes, throws and outcomes and draws every chart. For each analysis it runs the **Python engine** (`python/cornhole_biomech`) as a worker process. The engine streams progress as JSON lines and writes transparent CSV, JSON and plot outputs for each throw. A small Swift helper (`SceneVision`) uses Apple Vision to produce person masks, so background people are boxed out of the bag search.

For the current paired-camera collection, use **Import Takes** with matching `Take_<n>_Side` and `Take_<n>_Front` files. The app synchronizes the recordings, splits each take into throws, and combines side-view release analysis with front-view landing and body observations. See [two-camera takes](docs/APP_GUIDE.md#two-camera-takes-side--front).

The full derivations (projectile model, Kalman smoother, PnP, gravity calibration, effect sizes) are in **[Methods & Mathematics](docs/METHODS_AND_MATH.md)**.

## Quick start

**Requirements:** macOS 15+, Xcode with Swift 6.2, and Python 3.11 or 3.12. Setup needs internet access for Python packages. Allow about 5 GB free for the Python runtime, pose models and builds. The pose model and the archived app are stored with [Git LFS](https://git-lfs.com/) (GitHub Desktop includes it).

```bash
mkdir -p ~/GitHub && cd ~/GitHub
git lfs install  # GitHub Desktop includes LFS; CLI users install Git LFS first
git clone https://github.com/Berkonas/CornHoleBiomech.git
cd CornHoleBiomech
git lfs pull     # fetch the pose model and archived app
./setup.sh        # Python runtime in this checkout’s .venv plus pose models
./build_app.sh    # release build, ad-hoc signed, stored in dist/
./run_app.sh      # or double-click dist/Cornhole Biomechanics Lab.app
./scripts/install_desktop_shortcut.sh  # optional Desktop launch icon
```

**A session in five steps:** *Add Athlete* → *Import Throw* (select all the videos at once) → check for **Bag ✓ auto** in *Throws* → record **Hole · 3 / Board · 1 / Miss · 0** in *Results* → read the *Athlete summary*. The full walkthrough is in the **[app guide](docs/APP_GUIDE.md)**, and the recording setup is in the **[recording protocol](docs/RECORDING_PROTOCOL.md)**.

GitHub stores version history and synchronizes commits. The native app runs locally from your checkout, including when opened through the Desktop shortcut; it does not run on github.com. See [Repository workflow and storage](docs/REPOSITORY_WORKFLOW.md) for paths, backups, moving the checkout, and sharing it with collaborators.

### Command line

The engine also works without the app:

```bash
PYTHONPATH=python .venv/bin/python -m cornhole_biomech probe            # check backends
PYTHONPATH=python .venv/bin/python -m cornhole_biomech analyze clip.mov \
    --output out/ --trial-id t1 --athlete-id p1 \
    --view side --throwing-side right --target-direction left_to_right
```

Other subcommands: `compare-throws`, `athlete-dashboard`, `relationships`, `bag-benchmark`, `validate-tracking`, `calibrate-session` and more. Run `--help` to list them all.

## What it measures

| Level | Quantities |
|---|---|
| **Release** | speed, angle, height and forward position, each ± standard error from a least-squares launch fit |
| **Body at release** | elbow included angle, trunk lean, arm angle, backswing |
| **Swing** | peak wrist speed (arm lengths/s) and its timing, tempo (backswing ÷ forward swing), pendulum drive ratio |
| **Bag flight** | apex, flight time, first contact, drag-free model residual, bag energy, momentum, force and power |
| **Outcome** | PPR (4 × points per bag), In / On / Off %, landing position in board inches from an optional second camera |
| **Athlete** | consistency vs noise floor, release zones, scored-vs-missed effects, evidence chain, landing error budget |

Every metric is reported as `measured`, `estimated` (with a reason) or `unavailable` (with a reason), plus a GOOD / WARNING / POOR quality grade.

## How trustworthy is it?

- **562 Python tests at the migration baseline** cover kinematics, filtering, bag physics, statistics, library schema migration and the full pipeline. Native Swift tests cover persistence and migration. `./verify.sh` runs everything plus a signed release build.
- **[Stress test](docs/STRESS_TEST.md)** on simulated athletes whose true cause of misses is known: the outcome comparison makes at most ~5 % false claims, needs ~20–40 throws to detect a real cause, and the physics check names the true cause even with 10 throws.
- **Tracking accuracy:** blinded frames are exported for human raters (`tools/annotator.html`), then scored per tracker stage and flight phase, with inter-rater agreement. See [bag-tracking validation](docs/BAG_TRACKING_VALIDATION.md) and the [validation protocol](docs/VALIDATION_PROTOCOL.md).

## Limitations

Side-camera measurements are projected 2D. A paired front camera adds a separate frontal view and board-plane measurements. They are **not** true 3D joint angles, joint forces, torques, muscle activation or joint loading. The flight model is drag-free, and one camera cannot separate drag from motion away from the lens. Similarity to a reference throw does not prove better technique, and associations with outcomes do not establish cause and effect. Record at least 20 throws per athlete, preferably 30–40.

## Repository layout

```
app/            SwiftUI macOS app, SceneVision helper, native tests, icons & model assets
python/         cornhole_biomech: the scientific and video-processing engine
tests/          Python unit, scientific and integration tests
scripts/        setup, build, library, QA and benchmark helpers
tools/          annotator.html, a browser tool for blinded manual annotation
docs/           methods, validation, guides, and archive of earlier revisions
```

## Data

This public repository holds **code and documentation only**. Athlete recordings, athlete libraries, bag-validation frames and QA outputs are not published, and `.gitignore` keeps `data/` and `qa-artifacts/` out of Git. Third-party books and course handouts used during the project are not redistributed either.

To analyse your own throws, record them with the [recording protocol](docs/RECORDING_PROTOCOL.md) and import them in the app; it creates a library folder under `data/libraries/` in your checkout. The original project dataset is archived offline by the project owner and is available on request for course or research use.

## Documentation

Preparing the course report or presentation? Start with the **[Presentation and report guide](docs/PRESENTATION_AND_REPORT_GUIDE.md)** ([PDF](docs/PRESENTATION_AND_REPORT_GUIDE.pdf)).

| Start here | Science | Validation |
|---|---|---|
| [App guide](docs/APP_GUIDE.md) | [Methods & Mathematics](docs/METHODS_AND_MATH.md) | [Verification](docs/VERIFICATION.md) |
| [User guide](docs/USER_GUIDE.md) | [Biomechanics methods](docs/BIOMECHANICS_METHODS.md) | [Validation plan](docs/VALIDATION_PLAN.md) |
| [Recording protocol](docs/RECORDING_PROTOCOL.md) | [Full-throw methods](docs/FULL_THROW_METHODS.md) | [Stress test](docs/STRESS_TEST.md) |
| [Project structure](docs/PROJECT_STRUCTURE.md) | [Automatic tracking](docs/AUTOMATIC_TRACKING.md) | [Completion audit](docs/COMPLETION_AUDIT.md) |
| [Contributing](CONTRIBUTING.md) | [References](docs/REFERENCES.md) | [Light validation](docs/LIGHT_VALIDATION.md) |

## License

[MIT](LICENSE). Built as a course project for Biomechanics of Human Movement, Fall 2026.
