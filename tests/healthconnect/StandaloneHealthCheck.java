import org.cagnulen.qdomyoszwift.EllipticalRevolutionCounter;
import org.cagnulen.qdomyoszwift.EllipticalHealthPolicy;

public final class StandaloneHealthCheck {
    private static void check(boolean ok, String message) {
        if (!ok) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        EllipticalRevolutionCounter counter = new EllipticalRevolutionCounter();
        counter.sample(0, 60);
        for (int i = 1; i <= 60; i++) counter.sample(i * 1000L, 60);
        check(counter.getCompletedRevolutions() == 60, "60 rpm for 60 s");
        counter.sample(90000, 60);
        check(counter.getCompletedRevolutions() == 60, "No phantom revolutions during gap");
        counter.sample(91000, 60);
        check(counter.getCompletedRevolutions() == 61, "Resume after gap");
        counter.reset();
        check(counter.getCompletedRevolutions() == 0, "Reset");
        EllipticalHealthPolicy.Session s =
                new EllipticalHealthPolicy.Session(1000, 61000, 120, 400, 40);
        check(!EllipticalHealthPolicy.exportWalkingSteps(s), "Never export walking steps");
        check(EllipticalHealthPolicy.clientRecordId(s).equals(
                EllipticalHealthPolicy.clientRecordId(s)), "Stable record id");
        System.out.println("Elliptical health policy: OK");
    }
}
