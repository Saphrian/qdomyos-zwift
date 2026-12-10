import android.os.SystemClock;
import org.cagnulen.qdomyoszwift.EllipticalWorkoutBridge;

public final class StandaloneBridgeCheck {
    private static void check(boolean ok, String message) {
        if (!ok) throw new AssertionError(message);
    }
    public static void main(String[] args) {
        EllipticalWorkoutBridge.startWorkout();
        SystemClock.setElapsedRealtimeForTest(1000);
        EllipticalWorkoutBridge.updateCadence(60);
        SystemClock.setElapsedRealtimeForTest(2000);
        EllipticalWorkoutBridge.updateCadence(60);
        check(EllipticalWorkoutBridge.currentRevolutions() == 1, "One revolution");
        check(EllipticalWorkoutBridge.finishWorkout(-1, 10).isEmpty(), "Reject invalid metrics");
        check(EllipticalWorkoutBridge.currentRevolutions() == 1, "Workout remains active");
        String id = EllipticalWorkoutBridge.finishWorkout(10, 10);
        check(!id.isEmpty(), "Finish workout");
        check(EllipticalWorkoutBridge.lastWorkoutRevolutions() == 1, "Preserve count");
        check(EllipticalWorkoutBridge.finishWorkout(10, 10).isEmpty(), "Cannot finish twice");
        SystemClock.setElapsedRealtimeForTest(3000);
        EllipticalWorkoutBridge.onEllipticalCadence(0);
        check(EllipticalWorkoutBridge.lastWorkoutRevolutions() == 1, "Zero RPM does not start");
        EllipticalWorkoutBridge.onEllipticalCadence(60);
        SystemClock.setElapsedRealtimeForTest(4000);
        EllipticalWorkoutBridge.onEllipticalCadence(60);
        EllipticalWorkoutBridge.finishOnStatsReset(1.5, 25);
        check(EllipticalWorkoutBridge.lastWorkoutRevolutions() == 1, "Auto-start and reset");
        check(EllipticalWorkoutBridge.lastWorkoutEndEpochMs() > 0, "Session finished");
        System.out.println("Elliptical Android bridge: OK");
    }
}
