package mirrorline.probe;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Person;
import android.app.RemoteInput;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Bundle;
import android.util.Log;

public final class Publisher extends BroadcastReceiver {
    static final String TAG = "MirrorLineNotifProbe";
    static final String PACKAGE = "io.github.yildizib.mirrorline.probe.publisher";
    static final String REPLY = "probe.reply";
    static final String INPUT = "probe.text";

    @Override public void onReceive(Context context, Intent intent) {
        if (REPLY.equals(intent.getAction())) {
            Bundle result = RemoteInput.getResultsFromIntent(intent);
            Log.i(TAG, "publisher reply id=" + intent.getIntExtra("id", -1) +
                    " matched=" + (result != null && "fixture reply".contentEquals(result.getString(INPUT, ""))));
            return;
        }
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        int id = intent.getIntExtra("id", -1);
        String kind = intent.getStringExtra("kind");
        if (id < 0 || kind == null) return;
        if ("remove".equals(kind)) {
            manager.cancel(id);
            return;
        }
        manager.createNotificationChannel(new NotificationChannel("probe", "Probe", NotificationManager.IMPORTANCE_LOW));
        Notification.Builder builder = new Notification.Builder(context, "probe")
                .setSmallIcon(android.R.drawable.ic_dialog_email)
                .setContentTitle("Synthetic fixture")
                .setContentText(kind);
        switch (kind) {
            case "message":
            case "updated":
            case "reply-check":
                builder.setCategory(Notification.CATEGORY_MESSAGE)
                        .setGroup("fixture-thread")
                        .setStyle(new Notification.MessagingStyle(new Person.Builder().setName("Primary").build())
                                .addMessage(kind, System.currentTimeMillis(),
                                        new Person.Builder().setName("Fixture sender").build()))
                        .addAction(replyAction(context, id));
                break;
            case "service":
                builder.setCategory(Notification.CATEGORY_SERVICE).setOngoing(true);
                break;
            case "media":
                builder.setCategory(Notification.CATEGORY_TRANSPORT).setStyle(new Notification.MediaStyle());
                break;
            case "progress":
                builder.setProgress(100, 50, false);
                break;
            case "ungrouped":
                builder.setCategory(Notification.CATEGORY_MESSAGE);
                break;
            default:
                return;
        }
        manager.notify(id, builder.build());
        Log.i(TAG, "publisher posted id=" + id + " kind=" + kind);
    }

    private static Notification.Action replyAction(Context context, int id) {
        Intent reply = new Intent(context, Publisher.class).setAction(REPLY).putExtra("id", id);
        PendingIntent pending = PendingIntent.getBroadcast(context, id, reply,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_MUTABLE | PendingIntent.FLAG_ONE_SHOT);
        return new Notification.Action.Builder(null, "Reply", pending)
                .addRemoteInput(new RemoteInput.Builder(INPUT).build())
                .setSemanticAction(Notification.Action.SEMANTIC_ACTION_REPLY)
                .build();
    }
}
