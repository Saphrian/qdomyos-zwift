package org.cagnulen.qdomyoszwift;

import android.os.SystemClock;

/**
 * Java bridge for Qt/JNI. Call startWorkout at the beginning of an EL520 workout,
 * updateCadence from actual EL520 cadence (RPM), and finishWorkout at the end.
 * This class does not write walking steps to Health Connect.
 */
public final class EllipticalWorkoutBridge {
    private static final EllipticalRevolutionCounter counter = new EllipticalRevolutionCounter();
    private static long startedEpochMs = -1;
    private static long lastEndEpochMs = -1;
    private static long lastRevolutions = 0;
    private static double lastDistanceMeters = 0;
    private static double lastCaloriesKcal = 0;

    private EllipticalWorkoutBridge() {}

    public static synchronized void startWorkout() {
        counter.reset();
        startedEpochMs = System.currentTimeMillis();
        lastEndEpochMs = -1;
        lastRevolutions = 0;
    }

    /**
     * Called by the native elliptical metrics loop. Begin a session on the first
     * positive RPM; zero cadence alone must not create an empty workout.
     */
    public static synchronized void onEllipticalCadence(double revolutionsPerMinute) {
        if (!Double.isFinite(revolutionsPerMinute) || revolutionsPerMinute < 0 ||
                revolutionsPerMinute > 250) return;
        if (startedEpochMs < 0 && revolutionsPerMinute > 0) startWorkout();
        updateCadence(revolutionsPerMinute);
    }

    public static synchronized void finishOnStatsReset(double distanceKm, double caloriesKcal) {
        if (startedEpochMs < 0) return;
        finishWorkout(distanceKm * 1000.0, caloriesKcal);
    }

    public static synchronized void updateCadence(double revolutionsPerMinute) {
        if (startedEpochMs < 0) return;
        counter.sample(SystemClock.elapsedRealtime(), revolutionsPerMinute);
    }

    public static synchronized long currentRevolutions() {
        return startedEpochMs < 0 ? lastRevolutions : counter.getCompletedRevolutions();
    }

    /** Returns the completed workout key, or empty string if no workout was active. */
    public static synchronized String finishWorkout(double distanceMeters, double caloriesKcal) {
        if (startedEpochMs < 0) return "";
        if (!Double.isFinite(distanceMeters) || distanceMeters < 0 ||
                !Double.isFinite(caloriesKcal) || caloriesKcal < 0) {
            // Reject invalid device metrics without terminating the active workout.
            return "";
        }
        long end = Math.max(startedEpochMs + 1, System.currentTimeMillis());
        lastRevolutions = counter.getCompletedRevolutions();
        lastDistanceMeters = distanceMeters;
        lastCaloriesKcal = caloriesKcal;
        EllipticalHealthPolicy.Session session = new EllipticalHealthPolicy.Session(
                startedEpochMs, end, lastRevolutions, distanceMeters, caloriesKcal);
        lastEndEpochMs = end;
        startedEpochMs = -1;
        return EllipticalHealthPolicy.clientRecordId(session);
    }

    public static synchronized long lastWorkoutRevolutions() {
        return lastRevolutions;
    }

    public static synchronized long lastWorkoutEndEpochMs() {
        return lastEndEpochMs;
    }
}
