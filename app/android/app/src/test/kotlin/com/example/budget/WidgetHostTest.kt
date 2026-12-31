package br.com.jonatha.lume

import android.app.PendingIntent
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.graphics.Rect
import android.view.ViewGroup
import android.view.Gravity
import android.widget.ImageView
import android.graphics.drawable.BitmapDrawable
import org.robolectric.Robolectric
import org.robolectric.Shadows.shadowOf
import java.util.concurrent.TimeUnit
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.FrameLayout
import android.widget.TextView
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "pt-rBR-mdpi")
class WidgetHostTest {
    @Test fun chartSwitchesDirectionAndHidesWhenLocked() {
        val context = RuntimeEnvironment.getApplication()
        val tap = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val data = JSONObject("""{"value":"45,00","bars":[40,100],"labels":["01","02"],"incoming":{"value":"80,00","bars":[100,10],"labels":["01","02"]}}""")
        val options = Bundle().apply {
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,218)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,144)
        }
        for (kind in listOf(Panel.WeekChart, Panel.MonthChart)) {
            val config = JSONObject().put("show",true)
            val actions = mutableListOf<String>()
            fun render(visible: Boolean) = PanelView(context,kind,JSONObject(),config,data,visible,true) {
                actions.add(it)
                tap
            }.layout(options).apply(context,FrameLayout(context))
            val expense = render(true)
            assertEquals(View.VISIBLE, expense.findViewById<View>(R.id.cv_chart).visibility)
            assertTrue("chart" in actions)
            assertEquals("45,00", expense.findViewById<TextView>(R.id.cv_value).text.toString())
            config.put("chartIncome",true)
            assertEquals("80,00",render(true).findViewById<TextView>(R.id.cv_value).text.toString())
            actions.clear()
            val locked = render(false)
            assertEquals(View.GONE,locked.findViewById<View>(R.id.cv_chart).visibility)
            assertFalse("chart" in actions)
            assertNull(locked.findViewById<ImageView>(R.id.cv_chart).drawable)
        }
    }

    @Test fun renderAllAndLock() {
        val context = RuntimeEnvironment.getApplication()
        val tap = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        for (kind in Panel.values()) for (allowed in listOf(false,true)) for (w in listOf(128,340)) {
            val options=Bundle().apply{
                putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,w)
                putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,240)
            }
            val config=JSONObject().put("show",true)
              .put("style",JSONObject().put("symbol","plane").put("font","serif").put("centered",w<150))
            val data=if(allowed) JSONObject().put("value","120,00").put("title","Teste").put("progress",64) else JSONObject()
            val remote=PanelView(context,kind,JSONObject(),config,data,allowed,allowed){tap}.layout(options)
            val root=remote.apply(context,FrameLayout(context))
            root.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(240, View.MeasureSpec.EXACTLY))
            root.layout(0,0,w,240)
            val shown=root.findViewById<TextView>(R.id.cv_value)
            if (!allowed) {
                assertTrue(shown.text.toString().contains("Plus"))
                assertEquals(View.GONE, root.findViewById<View>(R.id.cv_buttons).visibility)
            } else if (kind != Panel.Quick) {
                assertEquals("120,00",shown.text.toString())
                assertEquals(View.VISIBLE,root.findViewById<View>(R.id.cv_bar).visibility)
                assertTrue(shown.measuredHeight > 0)
            }
        }
    }
    @Test fun allGridPlacements() {
        val context = RuntimeEnvironment.getApplication()
        val tap=PendingIntent.getActivity(context,0,Intent(context,MainActivity::class.java),PendingIntent.FLAG_IMMUTABLE)
        val registered=widgetSizes.values.flatMap { it.values }.toSet()
        assertEquals(39,registered.size)
        for ((panel,sizes) in widgetSizes) for ((grid,receiver) in sizes) {
            val (cols,rows)=grid.split("x").map { it.toInt() }
            val w=cols*78-16
            val h=rows*80-16
            val component = android.content.ComponentName(context,receiver)
            val info=context.packageManager.getReceiverInfo(component,android.content.pm.PackageManager.GET_META_DATA or android.content.pm.PackageManager.MATCH_DISABLED_COMPONENTS)
            val meta=info.loadXmlMetaData(context.packageManager,"android.appwidget.provider")!!
            while(meta.next()!=org.xmlpull.v1.XmlPullParser.START_TAG) {}
            val ns="http://schemas.android.com/apk/res/android"
            assertEquals(WidgetConfigureActivity::class.java.name,meta.getAttributeValue(ns,"configure"))
            assertEquals(5,meta.getAttributeIntValue(ns,"widgetFeatures",0))
            assertEquals(cols,meta.getAttributeIntValue(ns,"targetCellWidth",0))
            assertEquals(rows,meta.getAttributeIntValue(ns,"targetCellHeight",0))
            val image=meta.getAttributeResourceValue(ns,"previewImage",0)
            val sample=meta.getAttributeResourceValue(ns,"previewLayout",0)
            assertNotNull(context.getDrawable(image))
            assertTrue(android.view.LayoutInflater.from(context).inflate(sample,null) is android.widget.ImageView)
            meta.close()
            val opt=Bundle().apply{
                putParcelableArrayList(AppWidgetManager.OPTION_APPWIDGET_SIZES,arrayListOf(android.util.SizeF(w.toFloat(),h.toFloat())))
            }
            val cfg=JSONObject().put("show",true).put("style",JSONObject().put("size",130).put("symbol","plane"))
            val data=JSONObject().put("value","R$ 1.200,00").put("title","Saldo").put("progress",64).put("note","Carteira")
            val remote=PanelView(context,panel,JSONObject(),cfg,data,true,true){tap}.layout(opt)
            val root=remote.apply(context,FrameLayout(context))
            root.measure(View.MeasureSpec.makeMeasureSpec(w,View.MeasureSpec.EXACTLY),View.MeasureSpec.makeMeasureSpec(h,View.MeasureSpec.EXACTLY))
            root.layout(0,0,w,h)
            if(panel==Panel.Quick){
                assertTrue(root.findViewById<View>(if(cols==1)R.id.cv_single else R.id.cv_buttons).isShown ||
                    root.findViewById<View>(if(cols==1)R.id.cv_single else R.id.cv_buttons).visibility==View.VISIBLE)
            } else {
                val amount=root.findViewById<TextView>(R.id.cv_value)
                assertTrue("$panel $grid",amount.measuredHeight>0)
                assertTrue("$panel $grid",amount.text.isNotBlank())
                assertTrue("$panel $grid",amount.bottom<=h)
            }
        }
    }

    @Test fun perWidgetStyleAndTransparentContent() {
        val app = RuntimeEnvironment.getApplication()
        val tap = PendingIntent.getActivity(app, 0, Intent(app, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val options = Bundle().apply {
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,340)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,200)
        }
        val style = JSONObject("""{"background":"none","border":false,"showIcon":false,"valueFirst":true,
            "showTitle":false,"follow":true,"valueAlign":"end","vertical":"end","size":120}""")
        val config = JSONObject().put("style",style).put("show",true)
        val theme = JSONObject().put("ink",0xff34ddffL)
        val data = JSONObject().put("title","Main").put("value","123,45").put("note","note")
        fun render() = PanelView(app,Panel.Balance,theme,config,data,true,true){tap}
            .layout(options).apply(app,FrameLayout(app))
        val root = render()
        val image = (root.findViewById<ImageView>(R.id.cv_back).drawable as BitmapDrawable).bitmap
        assertEquals(0,image.getPixel(30,30))
        assertEquals(View.GONE,root.findViewById<View>(R.id.cv_heading).visibility)
        val top = root.findViewById<TextView>(R.id.cv_top_value)
        assertEquals("123,45",top.text.toString())
        assertEquals(0xff34ddff.toInt(),top.currentTextColor)
        assertEquals(Gravity.END,top.gravity and Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK)
        assertEquals(Gravity.BOTTOM,root.findViewById<android.widget.LinearLayout>(R.id.cv_body).gravity and Gravity.VERTICAL_GRAVITY_MASK)
        for (bg in listOf("solid","hills","gradient","dots","waves")) {
            style.put("background",bg).put("showValue",false).put("showTitle",true).put("detail",false)
            val hidden=render()
            assertEquals(View.GONE,hidden.findViewById<View>(R.id.cv_note).visibility)
            assertEquals(View.GONE,hidden.findViewById<View>(R.id.cv_icon).visibility)
            assertEquals("Main",hidden.findViewById<TextView>(R.id.cv_title).text.toString())
            for (id in listOf(R.id.cv_value,R.id.cv_top_value)) {
                val field=hidden.findViewById<TextView>(id)
                assertEquals(View.GONE,field.visibility)
                assertTrue(field.text.isEmpty())
                assertTrue(field.contentDescription.isNullOrBlank())
            }
        }
    }

    private fun bindShortcut() {
        val app=RuntimeEnvironment.getApplication()
        shadowOf(AppWidgetManager.getInstance(app)).addBoundWidget(55, AppWidgetProviderInfo().apply {
            provider=ComponentName(app, QuickWidget::class.java)
        })
    }

    @Test fun tapOpensShortcutAndDoubleTapEditsOnlyOnce() {
        val app=RuntimeEnvironment.getApplication()
        bindShortcut()
        for (double in listOf(true,false)) {
            val open=Intent(app,WidgetTapActivity::class.java).setAction(OPEN)
                .putExtra(KEY,55).putExtra(TAP,"income").apply { sourceBounds=Rect(0,0,80,80) }
            val controller=Robolectric.buildActivity(WidgetTapActivity::class.java,open).setup()
            val a=controller.get()
            if (double) a.findViewById<ViewGroup>(android.R.id.content).getChildAt(0).performClick()
            shadowOf(android.os.Looper.getMainLooper()).idleFor(500, TimeUnit.MILLISECONDS)
            val launch=shadowOf(app).nextStartedActivity
            assertNotNull(launch)
            assertEquals(if (double) "settings" else "income",launch.getStringExtra(TAP))
            assertEquals(55,launch.getIntExtra(KEY,-1))
            assertNull(shadowOf(app).nextStartedActivity)
            controller.pause().stop().destroy()
        }
    }

    @Test fun longPressEditRequiresAnExistingWidget() {
        val app=RuntimeEnvironment.getApplication()
        bindShortcut()
        for (id in listOf(-1,55)) {
            val change=Intent(app,WidgetConfigureActivity::class.java)
                .setAction(AppWidgetManager.ACTION_APPWIDGET_CONFIGURE)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,id)
            Robolectric.buildActivity(WidgetConfigureActivity::class.java,change).create()
            val launch=shadowOf(app).nextStartedActivity
            if(id==-1) assertNull(launch) else {
                assertNotNull(launch)
                assertEquals("settings",launch.getStringExtra(TAP))
                assertEquals(55,launch.getIntExtra(KEY,-1))
            }
        }
    }
}
