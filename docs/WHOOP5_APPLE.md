# WHOOPIE for WHOOP 5.0 and MG on iPhone and Mac

Select **WHOOP 5.0 / MG** before connecting in Live. Check that history sync completes. Live heart rate alone does not establish that overnight records reached WHOOPIE.

## What to check after a night

- **Sleep** can use heart rate when motion is sparse. A short threshold crossing cannot reconnect recordings separated by more than 20 minutes without data. Sleep stages remain estimates.
- **HRV and recovery** need usable beat intervals. A 500 ms filler at a resting heart rate below 100 bpm is excluded even if the corresponding heart rate arrives in a later sync. This applies as new records arrive. Existing stored history is not rewritten on upgrade. Recovery also needs a personal baseline.
- **Effort** uses heart rate. For sparse recordings, at least 20 distinct seconds and ten minutes of coverage are required. Each gap contributes at most two minutes. Two brief recordings an hour apart cannot meet that threshold by themselves.
- **Skin temperature** depends on firmware and worn samples. The Health tile chooses the latest available night first, then applies the absolute or deviation preference within that night.
- **Blood oxygen** is experimental and off by default. In Settings, enable **Experimental · Blood Oxygen**. A calibrated reading takes priority. The candidate never enters recovery, illness scoring or the calibrated oxygen field.

## Interpreting the oxygen comparison

For WHOOP 5/MG, the experimental estimate uses the [sampling-window proposal](https://github.com/ryanbr/noop/pull/2825). Within sleep sessions it accepts byte 82 values from 70 through 100. A gap over two seconds ends a burst. Each burst needs at least five distinct valid seconds. The tile reports the rounded average of burst medians. The sleep diagnostic also reports the original sample mean for comparison over the inspected session. A multi-session night can differ from a single-session diagnostic.

Agreement varies by device. Compare several nights with varying readings from the same strap and firmware before drawing conclusions. Keep the night boundaries, number of bursts and missing nights alongside the comparison. Missing data is not a zero. These estimates are unsuitable for medical decisions.

This change targets the shared Apple implementation. Android still uses its existing aggregation and gap rules.
