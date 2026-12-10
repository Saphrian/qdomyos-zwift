package org.cagnulen.qdomyoszwift;

/**
 * Pure policy for exporting elliptical workouts to Health Connect.
 * Keep pedal revolutions separate from walking steps.
 */
public final class EllipticalHealthPolicy {
    private EllipticalHealthPolicy() {}

    public static final class Session {
        public final long startEpochMs;
        public final long endEpochMs;
        public final long pedalRevolutions;
        public final double distanceMeters;
        public final double caloriesKcal;
        public Session(long startEpochMs, long endEpochMs, long pedalRevolutions,
                       double distanceMeters, double caloriesKcal) {
            if (startEpochMs < 0 || endEpochMs <= startEpochMs
                    || pedalRevolutions < 0 || !Double.isFinite(distanceMeters)
                    || distanceMeters < 0 || !Double.isFinite(caloriesKcal)
                    || caloriesKcal < 0) {
                throw new IllegalArgumentException("Invalid elliptical session");
            }
            this.startEpochMs = startEpochMs;
            this.endEpochMs = endEpochMs;
            this.pedalRevolutions = pedalRevolutions;
            this.distanceMeters = distanceMeters;
            this.caloriesKcal = caloriesKcal;
        }
    }

    /** Exercise sessions and metric records may be exported; walking steps never are. */
    public static boolean exportWalkingSteps(Session session) {
        return false;
    }

    /** Source-specific stable key for an idempotent workout export. */
    public static String clientRecordId(Session session) {
        return "qz-el520-elliptical-" + session.startEpochMs + "-" + session.endEpochMs;
    }
}
