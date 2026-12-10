package org.cagnulen.qdomyoszwift;

/**
 * Counts elliptical pedal revolutions independently of walking steps.
 * Feed timestamped cadence samples (revolutions per minute) while the workout is running.
 * No Health Connect StepsRecord must be generated from this counter.
 */
public final class EllipticalRevolutionCounter {
    private long previousTimestampMs = -1;
    private double previousRpm = 0.0;
    private double revolutions = 0.0;

    public void reset() {
        previousTimestampMs = -1;
        previousRpm = 0.0;
        revolutions = 0.0;
    }

    /** Updates using elapsed-realtime milliseconds (monotonic), not wall-clock time. */
    public void sample(long elapsedRealtimeMs, double rpm) {
        if (!Double.isFinite(rpm) || rpm < 0.0 || rpm > 250.0) {
            return;
        }
        if (previousTimestampMs >= 0) {
            long delta = elapsedRealtimeMs - previousTimestampMs;
            if (delta < 0) {
                // A new clock epoch requires a reset, never integrate negative time.
                reset();
            } else if (delta <= 10000) {
                // Integrate last-known cadence; avoid counting long gaps or disconnects.
                revolutions += previousRpm * (delta / 60000.0);
            }
        }
        previousTimestampMs = elapsedRealtimeMs;
        previousRpm = rpm;
    }

    public long getCompletedRevolutions() {
        return (long) Math.floor(revolutions);
    }

    public double getRevolutions() {
        return revolutions;
    }
}
