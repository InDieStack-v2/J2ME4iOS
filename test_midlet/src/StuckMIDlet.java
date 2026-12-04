import javax.microedition.lcdui.*;
import javax.microedition.midlet.MIDlet;

/** Spec 051 scenario 8 (test-hooks build only): ignores destroyApp and parks a thread in a native call that cannot be stopped. */
public class StuckMIDlet extends MIDlet {
    protected void startApp() {
        Display.getDisplay(this).setCurrent(new Canvas() {
            protected void paint(Graphics g) { g.setColor(0xc03020); g.fillRect(0, 0, getWidth(), getHeight()); }
        });
        new Thread() { public void run() { org.taho.test.Hang.forever(); } }.start();
    }
    protected void pauseApp() {}
    protected void destroyApp(boolean unconditional) {}
}
