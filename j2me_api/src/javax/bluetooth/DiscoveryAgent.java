package javax.bluetooth;

import java.util.Hashtable;

// "Nobody nearby": every search ends with nothing found, reported from its own daemon thread after a short delay (never on the
// caller's thread), the way it arrives on a phone with nobody in range. Same behaviour as the Android build's fake agent.
public class DiscoveryAgent {
	public static final int NOT_DISCOVERABLE = 0;
	public static final int GIAC = 0x9E8B33;
	public static final int LIAC = 0x9E8B00;
	public static final int CACHED = 0x00;
	public static final int PREKNOWN = 0x01;

	private static final int FAKE_SEARCH_MS = 300;
	private final Object lock = new Object();
	private DiscoveryListener inquiry;
	private final Hashtable searches = new Hashtable();
	private int maxId = 1;

	DiscoveryAgent() { }

	private static void later(final Runnable task) {
		Thread t = new Thread(new Runnable() {
			public void run() {
				try { Thread.sleep(FAKE_SEARCH_MS); } catch (InterruptedException e) { return; }
				task.run();
			}
		}, "taho-bluetooth-search");
		t.setDaemon(true);
		t.start();
	}

	public RemoteDevice[] retrieveDevices(int option) {
		if (option != CACHED && option != PREKNOWN) throw new IllegalArgumentException();
		return null;
	}

	public boolean startInquiry(int accessCode, final DiscoveryListener listener) throws BluetoothStateException {
		if (listener == null) throw new NullPointerException();
		if (accessCode != GIAC && accessCode != LIAC && (accessCode < 0x9E8B00 || accessCode > 0x9E8B3F)) throw new IllegalArgumentException();
		synchronized (lock) {
			if (inquiry != null) return false;
			inquiry = listener;
		}
		later(new Runnable() {
			public void run() {
				synchronized (lock) {
					if (inquiry != listener) return; // cancelled meanwhile
					inquiry = null;
				}
				listener.inquiryCompleted(DiscoveryListener.INQUIRY_COMPLETED);
			}
		});
		return true;
	}

	public boolean cancelInquiry(DiscoveryListener listener) {
		if (listener == null) throw new NullPointerException();
		synchronized (lock) {
			if (inquiry != listener) return false;
			inquiry = null;
		}
		listener.inquiryCompleted(DiscoveryListener.INQUIRY_TERMINATED);
		return true;
	}

	public int searchServices(int[] attrSet, UUID[] uuidSet, RemoteDevice btDev, final DiscoveryListener listener)
			throws BluetoothStateException {
		if (uuidSet == null || btDev == null || listener == null) throw new NullPointerException();
		final Integer id;
		synchronized (lock) {
			id = new Integer(maxId++);
			searches.put(id, listener);
		}
		later(new Runnable() {
			public void run() {
				synchronized (lock) {
					if (searches.remove(id) == null) return; // cancelled meanwhile
				}
				listener.serviceSearchCompleted(id.intValue(), DiscoveryListener.SERVICE_SEARCH_DEVICE_NOT_REACHABLE);
			}
		});
		return id.intValue();
	}

	public boolean cancelServiceSearch(int transID) {
		DiscoveryListener listener;
		synchronized (lock) {
			listener = (DiscoveryListener) searches.remove(new Integer(transID));
		}
		if (listener == null) return false;
		listener.serviceSearchCompleted(transID, DiscoveryListener.SERVICE_SEARCH_TERMINATED);
		return true;
	}

	public String selectService(UUID uuid, int security, boolean master) throws BluetoothStateException {
		if (uuid == null) throw new NullPointerException();
		return null; // nobody nearby
	}
}
