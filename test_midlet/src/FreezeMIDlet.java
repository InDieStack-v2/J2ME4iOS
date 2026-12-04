import javax.microedition.lcdui.*;
import javax.microedition.midlet.MIDlet;

/** Spec 051 scenario 7: draws one picture, then 1.5 s later a repaint loops forever inside paint (the host must end it). */
public class FreezeMIDlet extends MIDlet {
    volatile boolean armed;

    protected void startApp() {
        final Canvas canvas = new Canvas() {
            protected void paint(Graphics g) {
                g.setColor(0x2060c0); g.fillRect(0, 0, getWidth(), getHeight());
                if (armed) for (;;) { /* never returns */ }
            }
        };
        Display.getDisplay(this).setCurrent(canvas);
        new Thread() {
            public void run() {
                try { Thread.sleep(1500); } catch (InterruptedException e) {}
                armed = true;
                canvas.repaint();
            }
        }.start();
    }
    protected void pauseApp() {}
    protected void destroyApp(boolean unconditional) {}
}
