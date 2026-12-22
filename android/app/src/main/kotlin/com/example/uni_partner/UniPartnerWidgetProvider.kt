package com.example.uni_partner

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import es.antonborri.home_widget.HomeWidgetLaunchIntent

class UniPartnerWidgetProvider : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.unipartner_widget_layout)

            val dateLabel = widgetData.getString("today_date_label", "Today") ?: "Today"
            val summaryText = widgetData.getString("today_summary_text", "Today's Schedule") ?: "Today's Schedule"
            val lowAttendanceAlert = widgetData.getString("low_attendance_alert", "") ?: ""

            views.setTextViewText(R.id.today_date_label, dateLabel)
            views.setTextViewText(R.id.today_summary_text, summaryText)

            if (lowAttendanceAlert.isNotBlank()) {
                views.setTextViewText(R.id.low_attendance_alert, lowAttendanceAlert)
                views.setViewVisibility(R.id.low_attendance_alert, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.low_attendance_alert, View.GONE)
            }

            // Set up RemoteViewsAdapter for the scrollable ListView
            val intent = Intent(context, UniPartnerWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            views.setRemoteAdapter(R.id.widget_list_view, intent)
            views.setEmptyView(R.id.widget_list_view, R.id.widget_empty_view)

            // PendingIntent to launch MainActivity on tap
            val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java
            )
            views.setOnClickPendingIntent(R.id.widget_container, pendingIntent)

            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, R.id.widget_list_view)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
