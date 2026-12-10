package org.cagnulen.qdomyoszwift;

import org.junit.Test;
import static org.junit.Assert.*;

public class EllipticalRevolutionCounterTest {
    @Test public void countsRevolutionsWithoutCreatingSteps() {
        EllipticalRevolutionCounter c = new EllipticalRevolutionCounter();
        c.sample(1000, 60);
        c.sample(61000, 60); // >10s gap deliberately ignored
        assertEquals(0, c.getCompletedRevolutions());
        c.sample(62000, 60);
        assertEquals(1, c.getCompletedRevolutions());
    }

    @Test public void ignoresInvalidCadenceAndDisconnectionGaps() {
        EllipticalRevolutionCounter c = new EllipticalRevolutionCounter();
        c.sample(1000, 120);
        c.sample(2000, Double.NaN);
        c.sample(3000, 120);
        assertEquals(4, c.getCompletedRevolutions());
        c.sample(30000, 120);
        assertEquals(4, c.getCompletedRevolutions());
    }

    @Test public void resetClearsSession() {
        EllipticalRevolutionCounter c = new EllipticalRevolutionCounter();
        c.sample(0, 60);
        c.sample(1000, 60);
        c.reset();
        assertEquals(0, c.getCompletedRevolutions());
    }
}
