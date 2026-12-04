import javax.bluetooth.*;
import javax.microedition.lcdui.*;
import javax.microedition.midlet.MIDlet;

/** Spec 051 scenario 14: what a game sees of Bluetooth. Off: BluetoothStateException. On: a local device, an inquiry that finds nobody. */
public class BtMIDlet extends MIDlet implements DiscoveryListener {
    Display display;
    StringBuffer report = new StringBuffer();
    int found = 0;

    protected void startApp() {
        display = Display.getDisplay(this);
        display.setCurrent(new Form("Bt"));
        try {
            LocalDevice d = LocalDevice.getLocalDevice();
            report.append("device ").append(d.getFriendlyName()).append(" power=").append(LocalDevice.isPowerOn()).append('\n');
            d.getDiscoveryAgent().startInquiry(DiscoveryAgent.GIAC, this);
        } catch (Throwable t) {
            report.append("ERR ").append(t.getClass().getName()).append(' ').append(t.getMessage()).append('\n');
            show();
        }
    }

    void show() {
        Alert a = new Alert("Bt", report.toString(), null, AlertType.INFO);
        a.setTimeout(Alert.FOREVER);
        display.setCurrent(a, new Form("Bt"));
    }

    public void deviceDiscovered(RemoteDevice d, DeviceClass c) { found++; }
    public void servicesDiscovered(int t, ServiceRecord[] s) { }
    public void serviceSearchCompleted(int t, int r) { }
    public void inquiryCompleted(int r) { report.append("inquiry done code=").append(r).append(" found=").append(found).append('\n'); show(); }

    protected void pauseApp() {}
    protected void destroyApp(boolean unconditional) {}
}
