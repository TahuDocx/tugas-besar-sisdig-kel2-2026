"""Qt bridge between SimWindow.qml and sim_runner (cordic-sim-py)."""

from PySide6.QtCore import Property, QObject, Slot

from sim_runner import (FUNCS, WORST_POINTS, errorSweep, formatDuration, fpgaCycles, fpgaTime,
                        minIterations, simulateTimed, worstSweep)


class SimBackend(QObject):
    """Stateless: QML calls run() with the form values and shows the returned texts."""

    # === SELECTOR ===

    def _getFuncs(self):
        """Returns the function names cordic-sim-py supports, in display order."""
        return list(FUNCS)

    funcs = Property("QVariantList", _getFuncs, constant=True)

    # === SIMULATION ===

    @Slot(str, str, int, bool, int, int, float, result="QVariantMap")
    def run(self, func, t_text, n, use_fixed, frac, width, clock_mhz):
        """Returns {"report": iteration table, "timing": one-line Python time + FPGA estimate}.

        On invalid form values report is "Error: ..." and timing is "". A bad clock only
        blanks the FPGA part of timing. No side effects.
        """
        try:
            report, seconds = simulateTimed(func, t_text, n, use_fixed, frac, width)
        except ValueError as err:
            return {"report": f"Error: {err}.", "timing": ""}
        timing = f"Python compute: {formatDuration(seconds)}"
        try:
            fpga = formatDuration(fpgaTime(n, clock_mhz))
            timing += (f"    |    FPGA estimate: {fpgaCycles(n)} cycles @ {clock_mhz:g} MHz"
                       f" = {fpga}  (iterative: 1 load + {n} iterations)")
        except ValueError as err:
            timing += f"    |    FPGA estimate: {err}"
        return {"report": report, "timing": timing}

    @Slot(str, str, int, bool, int, int, str, result="QVariantMap")
    def sweep(self, func, t_text, n_max, use_fixed, frac, width, tol_text):
        """Returns the error-vs-iterations data for n = 1 .. n_max as
        {"fixed": [[n, err], ...], "ideal": [[n, err], ...], "worst": [[n, err], ...],
         "worstPoints": int, "error": text, "tol": float, "minFixed": int, "minIdeal": int,
         "tolError": text}.

        "fixed"/"ideal" are errorSweep at this one t ("fixed" is [] when use_fixed is False).
        "worst" is worstSweep: the worst case over WORST_POINTS inputs across the whole range,
        in fixed point when use_fixed, else float. minFixed/minIdeal are minIterations
        (sweep script rule: smallest n whose worst-case error <= tol, 0 = not reached) on the
        fixed and float worst-case series. On invalid form values the lists are [] and error
        is "Error: ..."; on a bad tolerance tol is 0, both mins are 0 and tolError says why.
        No side effects.
        """
        out = {"fixed": [], "ideal": [], "worst": [], "worstPoints": WORST_POINTS, "error": "",
               "tol": 0.0, "minFixed": 0, "minIdeal": 0, "tolError": ""}
        try:
            out["ideal"] = errorSweep(func, t_text, n_max, False, frac, width)
            worst_ideal = worstSweep(func, n_max, False, frac, width)
            worst_fixed = []
            if use_fixed:
                out["fixed"] = errorSweep(func, t_text, n_max, True, frac, width)
                worst_fixed = worstSweep(func, n_max, True, frac, width)
            out["worst"] = worst_fixed if use_fixed else worst_ideal
        except ValueError as err:
            out["ideal"], out["fixed"], out["worst"] = [], [], []
            out["error"] = f"Error: {err}."
            return out
        try:
            tol = float(tol_text.strip())
            out["minIdeal"] = minIterations(worst_ideal, tol)
            out["minFixed"] = minIterations(worst_fixed, tol)
            out["tol"] = tol
        except ValueError:
            out["minIdeal"], out["minFixed"] = 0, 0
            out["tolError"] = "tolerance must be a finite number > 0"
        return out
