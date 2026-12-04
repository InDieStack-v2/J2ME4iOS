import javax.microedition.lcdui.*;
import javax.microedition.midlet.MIDlet;

/** Spec 051 scenario 13: a Form with a TextField (max 8) and a TextBox; the Alert shows what the game received. */
public class TextMIDlet extends MIDlet implements CommandListener {
    Display display;
    Form form;
    TextField field;
    TextBox box;
    final Command done = new Command("Done", Command.OK, 1);
    final Command box_ = new Command("TextBox", Command.SCREEN, 2);
    final Command boxDone = new Command("Ok", Command.OK, 1);

    protected void startApp() {
        display = Display.getDisplay(this);
        form = new Form("Name please");
        field = new TextField("Name", "", 8, TextField.ANY);
        form.append(field);
        form.addCommand(done);
        form.addCommand(box_);
        form.setCommandListener(this);
        display.setCurrent(form);
    }

    public void commandAction(Command c, Displayable d) {
        if (c == done) {
            display.setCurrent(new Alert("Hello", "got [" + field.getString() + "]", null, null), form);
        } else if (c == box_) {
            box = new TextBox("Box", "abc", 20, TextField.ANY);
            box.addCommand(boxDone);
            box.setCommandListener(this);
            display.setCurrent(box);
        } else if (c == boxDone) {
            display.setCurrent(new Alert("Box", "box [" + box.getString() + "]", null, null), form);
        }
    }

    protected void pauseApp() {}
    protected void destroyApp(boolean unconditional) {}
}
