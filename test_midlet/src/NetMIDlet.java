import java.io.InputStream;
import javax.microedition.io.Connector;
import javax.microedition.io.HttpConnection;
import javax.microedition.lcdui.*;
import javax.microedition.midlet.MIDlet;

/** Spec 051 scenario 15: HTTP, HTTPS, a dead host and a Bluetooth URL through Connector; an Alert shows what each did so far. */
public class NetMIDlet extends MIDlet {
    Display display;
    Form form = new Form("Net");
    StringBuffer report = new StringBuffer();

    protected void startApp() {
        display = Display.getDisplay(this);
        display.setCurrent(form);
        String[] urls = { "http://no-such-host.invalid/", "btspp://localhost:1234", "http://example.com/", "https://www.google.com/", "https://example.com/" };
        for (int i = 0; i < urls.length; i++) {
            final String u = urls[i];
            new Thread() { public void run() { try1(u); } }.start();
            try { Thread.sleep(1500); } catch (InterruptedException e) { }
        }
    }

    synchronized void show(String line) {
        report.append(line).append('\n');
        Alert a = new Alert("Net", report.toString(), null, AlertType.INFO);
        a.setTimeout(Alert.FOREVER);
        display.setCurrent(a, form);
    }

    void try1(String url) {
        String r;
        try {
            HttpConnection c = (HttpConnection) Connector.open(url);
            int code = c.getResponseCode();
            InputStream in = c.openInputStream();
            int n = 0, b;
            while ((b = in.read()) != -1) n++;
            in.close(); c.close();
            r = code + " " + n + " bytes";
        } catch (Throwable t) {
            r = "ERR " + t.getClass().getName() + " " + t.getMessage();
        }
        show(url + " -> " + r);
    }

    protected void pauseApp() {}
    protected void destroyApp(boolean unconditional) {}
}
