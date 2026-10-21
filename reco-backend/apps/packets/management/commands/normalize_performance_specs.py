"""
Recompute `normalized_value` for `processor` and `graphics` from the objective
benchmark table (apps.comparisons.benchmarks).

Why: the hand-assigned values were saturated and non-monotonic — an RTX 5080
(38k), RTX 5070 (31k) and RTX 4070 (27k) all scored 1.00, while the *weaker*
RTX 4000 Ada (20k) also scored 1.00 and the stronger RTX 5060 (23k) scored
0.98. Identical spec strings even carried different values. The scorer
therefore could not see that a flagship GPU beats a mid-range one, so the most
powerful machine lost on secondary dimensions like weight.

Design constraints:
  * strictly monotonic in benchmark score, so stronger hardware always scores
    at least as high;
  * band-preserving — every discrete GPU stays above the 0.80 `graphics` floor
    used by the demanding-gaming intent profile, and integrated graphics stay
    well below it, so hard filters keep behaving as before;
  * spread at the top, so 5060 < 4070 < 5070 < 5080 is visible to ranking.

Idempotent; safe to re-run.

Usage:
    python manage.py normalize_performance_specs
    python manage.py normalize_performance_specs --dry-run
"""
from django.core.management.base import BaseCommand

from apps.comparisons import benchmarks
from apps.packets.models import FeatureValue

# (benchmark score, normalized value) anchors — linearly interpolated between.
GPU_ANCHORS = [
    (800, 0.10),     # ARM / tablet graphics
    (1200, 0.18),    # Intel UHD
    (1500, 0.24),    # Intel integrated
    (2200, 0.30),    # Iris Xe
    (2500, 0.34),    # Radeon integrated
    (3500, 0.42),    # Intel Arc integrated
    (4200, 0.50),    # Arc 140V
    (14000, 0.82),   # RTX 4050 — entry discrete, must clear the 0.80 floor
    (19000, 0.86),   # RTX 4060
    (20000, 0.87),   # RTX 4000 Ada
    (23000, 0.90),   # RTX 5060
    (27000, 0.93),   # RTX 4070
    (31000, 0.96),   # RTX 5070
    (38000, 1.00),   # RTX 5080
]

CPU_ANCHORS = [
    (5000, 0.22),    # MediaTek tablet class
    (11000, 0.42),   # Core i3
    (14000, 0.55),
    (16000, 0.62),
    (18000, 0.68),
    (20000, 0.72),   # premium low-power (Ultra 7 258V) — capable for office/dev
    (22000, 0.75),
    (24000, 0.78),
    (26000, 0.81),   # Ultra 7 155H
    (28000, 0.85),
    (30000, 0.88),
    (33000, 0.91),   # Core Ultra 7 HX
    (35000, 0.94),   # i7-14650HX
    (40000, 0.98),   # Core Ultra 9 HX
    (42000, 1.00),   # Core i9 HX
]


def _interpolate(score, anchors):
    """Piecewise-linear map from benchmark score to a 0..1 normalized value."""
    if score <= anchors[0][0]:
        return anchors[0][1]
    if score >= anchors[-1][0]:
        return anchors[-1][1]
    for (low_score, low_norm), (high_score, high_norm) in zip(anchors, anchors[1:]):
        if low_score <= score <= high_score:
            span = high_score - low_score
            if span <= 0:
                return high_norm
            ratio = (score - low_score) / span
            return low_norm + ratio * (high_norm - low_norm)
    return anchors[-1][1]


SPECS = {
    'processor': (benchmarks.cpu_score, CPU_ANCHORS),
    'graphics': (benchmarks.gpu_score, GPU_ANCHORS),
}


class Command(BaseCommand):
    help = "Recompute processor/graphics normalized_value from benchmark scores (monotonic)."

    def add_arguments(self, parser):
        parser.add_argument("--dry-run", action="store_true", help="Show changes without saving.")

    def handle(self, *args, **options):
        dry = options["dry_run"]

        for code, (score_fn, anchors) in SPECS.items():
            changed = 0
            unmatched = []
            rows = []
            for fv in FeatureValue.objects.filter(feature__feature_code=code).select_related('product'):
                score = score_fn(fv.value)
                if not score:
                    unmatched.append(f"{fv.product.model}: {fv.value}")
                    continue
                new_value = round(_interpolate(score, anchors), 3)
                rows.append((score, fv.normalized_value, new_value, str(fv.value)[:44]))
                if fv.normalized_value != new_value:
                    if not dry:
                        fv.normalized_value = new_value
                        fv.save(update_fields=["normalized_value"])
                    changed += 1

            self.stdout.write(f"\n=== {code} ===")
            for score, old, new, label in sorted(set(rows), reverse=True):
                marker = "" if old == new else f"  (was {old})"
                self.stdout.write(f"  bench={score:>6.0f}  norm={new:<5}{marker}  {label}")
            self.stdout.write(f"  -> {changed} value(s) {'would change' if dry else 'updated'}")
            for miss in unmatched:
                self.stderr.write(self.style.WARNING(f"  NO BENCHMARK MATCH: {miss}"))

        self.stdout.write(self.style.SUCCESS(
            "\nDone (dry run)." if dry else "\nDone. Normalization is now monotonic in benchmark score."
        ))
