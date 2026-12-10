package org.cagnulen.qdomyoszwift;

import org.junit.Test;
import static org.junit.Assert.*;

public class EllipticalHealthPolicyTest {
    @Test public void neverExportsPedalRevolutionsAsWalkingSteps() {
        EllipticalHealthPolicy.Session s = new EllipticalHealthPolicy.Session(
                1000, 61000, 120, 400, 40);
        assertFalse(EllipticalHealthPolicy.exportWalkingSteps(s));
        assertEquals(120, s.pedalRevolutions);
    }

    @Test public void repeatedSessionHasStableRecordId() {
        EllipticalHealthPolicy.Session a = new EllipticalHealthPolicy.Session(
                1000, 61000, 120, 400, 40);
        EllipticalHealthPolicy.Session b = new EllipticalHealthPolicy.Session(
                1000, 61000, 130, 410, 42);
        assertEquals(EllipticalHealthPolicy.clientRecordId(a),
                     EllipticalHealthPolicy.clientRecordId(b));
    }

    @Test(expected = IllegalArgumentException.class)
    public void rejectsInvalidSession() {
        new EllipticalHealthPolicy.Session(1000, 1000, 0, 0, 0);
    }
}
