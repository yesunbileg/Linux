import android.content.*;
import android.database.Cursor;
import android.net.Uri;
import android.os.Looper;
import java.io.*;
import org.json.JSONObject;

public class PhoneClipboard {
    public static void main(String[] args) {
        try { transfer(); } catch (Throwable e) { System.err.println(e.toString()); System.exit(1); }
        System.exit(0);
    }
    private static void transfer() throws Exception {
        Looper.prepareMainLooper();
        Class.forName("com.genymobile.scrcpy.Workarounds").getMethod("apply").invoke(null);
        Context context = (Context) Class.forName("com.genymobile.scrcpy.FakeContext").getMethod("get").invoke(null);
        ClipboardManager manager = (ClipboardManager) context.getSystemService(Context.CLIPBOARD_SERVICE);
        ClipData clip = manager.getPrimaryClip();
        CharSequence text = clip != null && clip.getItemCount() > 0 ? clip.getItemAt(0).getText() : null;
        long textTime = text != null ? clip.getDescription().getTimestamp() : -1;
        JSONObject header = new JSONObject();
        header.put("text_time", textTime);
        System.out.write((header.toString()+"\n").getBytes("UTF-8"));
        if (text != null) System.out.write(text.toString().getBytes("UTF-8"));
        System.out.flush();
    }
}
