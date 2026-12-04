import javax.microedition.lcdui.*;
import javax.microedition.midlet.MIDlet;

/** Spec 051 scenario 7: draws one picture, then loops forever inside paint (the game freezes, the host must end it). */
public class FreezeMIDlet extends MIDlet {
    protected void startApp() {
        Display.getDisplay(this).setCurrent(new Canvas() {
            int paints;
            protected void paint(Graphics g) {
                g.setColor(0x2060c0); g.fillRect(0, 0, getWidth(), getHeight());
                if (++paints > 3) for (;;) { /* never returns */ }
            }
        });
    }
    protected void pauseApp() {}
    protected void destroyApp(boolean unconditional) {}
}
