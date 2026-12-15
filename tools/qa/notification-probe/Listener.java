package mirrorline.probe;

import android.app.Notification;
import android.app.PendingIntent;
import android.app.RemoteInput;
import android.content.Intent;
import android.os.Bundle;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;
import android.util.Log;
import java.util.Arrays;

public final class Listener extends NotificationListenerService {
    @Override public void onListenerConnected() {
        Log.i(Publisher.TAG, "listener connected");
    }

    @Override public void onNotificationPosted(StatusBarNotification status) {
        if (!Publisher.PACKAGE.equals(status.getPackageName())) return;
        Notification notification = status.getNotification();
        String kind = notification.extras.getString(Notification.EXTRA_TEXT, "");
        Notification.Action reply = findReply(notification);
        Log.i(Publisher.TAG, "listener posted id=" + status.getId() + " kind=" + kind +
                " key=" + status.getKey() + " group=" + notification.getGroup() +
                " category=" + notification.category + " ongoing=" + status.isOngoing() +
                " progress=" + notification.extras.getInt(Notification.EXTRA_PROGRESS_MAX) +
                " media=" + Notification.MediaStyle.class.getName().equals(
                        notification.extras.getString(Notification.EXTRA_TEMPLATE)) +
                " messaging=" + Notification.MessagingStyle.class.getName().equals(
                        notification.extras.getString(Notification.EXTRA_TEMPLATE)) +
                " remoteInput=" + (reply != null));
        if ("reply-check".equals(kind) && reply != null) reply(reply);
    }

    @Override public void onNotificationRemoved(StatusBarNotification status, RankingMap ranking, int reason) {
        if (!Publisher.PACKAGE.equals(status.getPackageName())) return;
        boolean active = Arrays.stream(getActiveNotifications()).anyMatch(item -> item.getKey().equals(status.getKey()));
        Log.i(Publisher.TAG, "listener removed id=" + status.getId() + " reason=" + reason + " active=" + active);
    }

    private static Notification.Action findReply(Notification notification) {
        if (notification.actions == null) return null;
        for (Notification.Action action : notification.actions) {
            RemoteInput[] inputs = action.getRemoteInputs();
            if (action.actionIntent != null && inputs != null &&
                    Arrays.stream(inputs).anyMatch(RemoteInput::getAllowFreeFormInput)) return action;
        }
        return null;
    }

    private void reply(Notification.Action action) {
        RemoteInput input = Arrays.stream(action.getRemoteInputs())
                .filter(RemoteInput::getAllowFreeFormInput).findFirst().orElseThrow();
        Bundle results = new Bundle();
        results.putCharSequence(input.getResultKey(), "fixture reply");
        Intent intent = new Intent();
        RemoteInput.addResultsToIntent(new RemoteInput[]{input}, intent, results);
        try {
            action.actionIntent.send(this, 0, intent);
        } catch (PendingIntent.CanceledException exception) {
            Log.e(Publisher.TAG, "fixture PendingIntent canceled", exception);
        }
    }
}
