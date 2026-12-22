package com.example.uni_partner

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONObject

class UniPartnerWidgetService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return UniPartnerRemoteViewsFactory(this.applicationContext)
    }
}

class UniPartnerRemoteViewsFactory(private val context: Context) :
    RemoteViewsService.RemoteViewsFactory {

    private var itemsList = ArrayList<JSONObject>()

    override fun onCreate() {}

    override fun onDataSetChanged() {
        itemsList.clear()
        try {
            val widgetData = HomeWidgetPlugin.getData(context)
            val jsonStr = widgetData.getString("widget_items_json", "[]") ?: "[]"
            val jsonArray = JSONArray(jsonStr)
            for (i in 0 until jsonArray.length()) {
                itemsList.add(jsonArray.getJSONObject(i))
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    override fun onDestroy() {
        itemsList.clear()
    }

    override fun getCount(): Int = itemsList.size

    override fun getViewAt(position: Int): RemoteViews? {
        if (position < 0 || position >= itemsList.size) return null

        val views = RemoteViews(context.packageName, R.layout.unipartner_widget_item)
        try {
            val item = itemsList[position]
            val type = item.optString("type", "class")
            val title = item.optString("title", "")
            val subtitle = item.optString("subtitle", "")
            val badge = item.optString("badge", "")
            val isAlert = item.optBoolean("isAlert", false)

            views.setTextViewText(R.id.widget_item_title, title)
            views.setTextViewText(R.id.widget_item_subtitle, subtitle)
            views.setTextViewText(R.id.widget_item_badge, badge)

            if (type == "class") {
                views.setTextViewText(R.id.widget_item_type, "CLASS")
                views.setInt(R.id.widget_item_type, "setBackgroundColor", Color.parseColor("#312E81"))
            } else {
                views.setTextViewText(R.id.widget_item_type, "DUE")
                views.setInt(R.id.widget_item_type, "setBackgroundColor", Color.parseColor("#991B1B"))
            }

            if (isAlert) {
                views.setInt(R.id.widget_item_badge, "setBackgroundColor", Color.parseColor("#FCA5A5"))
                views.setTextColor(R.id.widget_item_badge, Color.parseColor("#7F1D1D"))
            } else {
                views.setInt(R.id.widget_item_badge, "setBackgroundColor", Color.parseColor("#FEF08A"))
                views.setTextColor(R.id.widget_item_badge, Color.parseColor("#713F12"))
            }
        } catch (e: Exception) {
            e.printStackTrace()
        }

        return views
    }

    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount(): Int = 1
    override fun getItemId(position: Int): Long = position.toLong()
    override fun hasStableIds(): Boolean = true
}
