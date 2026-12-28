package br.com.jonatha.lume

import com.android.billingclient.api.*
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

// Optional distribution only. No BillingClient in the standard GPL package.
internal class PlayBridge(private val activity: MainActivity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "centavento/play")
    private val subscription = "centavento.plus"
    private val lifetime = "centavento.plus.lifetime"
    private val options = mutableMapOf<String, Pair<ProductDetails,String?>>()
    private val waiting = mutableListOf<(Boolean)->Unit>()
    private var closed = false
    private val billing = BillingClient.newBuilder(activity)
        .setListener { result, _ -> activity.runOnUiThread {
            if (!closed) channel.invokeMethod("changed",result.responseCode)
        } }
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .enableAutoServiceReconnection().build()

    init {
        channel.setMethodCallHandler { call, reply ->
            if (closed) return@setMethodCallHandler reply.error("closed",null,null)
            connect { ready ->
                if (!ready) reply.error("store",null,null)
                else when (call.method) {
                    "catalog" -> { options.clear(); catalog(reply, false, mutableMapOf()) }
                    "owned" -> owned(reply,false,mutableListOf())
                    "buy" -> buy(call.argument<String>("key"),call.argument<String>("account"),reply)
                    else -> reply.notImplemented()
                }
            }
        }
    }
    private fun connect(action:(Boolean)->Unit) {
        if (billing.isReady) return action(true)
        waiting.add(action)
        if (waiting.size>1) return
        billing.startConnection(object:BillingClientStateListener {
            override fun onBillingSetupFinished(result:BillingResult) {
                val callbacks=waiting.toList()
                waiting.clear()
                if (!closed) callbacks.forEach { it(result.responseCode==BillingClient.BillingResponseCode.OK) }
            }
            override fun onBillingServiceDisconnected() = Unit
        })
    }
    private fun kind(sub:Boolean)=if(sub) BillingClient.ProductType.SUBS else BillingClient.ProductType.INAPP
    private fun catalog(reply:MethodChannel.Result, sub:Boolean, prices:MutableMap<String,String>) {
        val id=if(sub) subscription else lifetime
        val product=QueryProductDetailsParams.Product.newBuilder().setProductId(id).setProductType(kind(sub)).build()
        val query=QueryProductDetailsParams.newBuilder().setProductList(listOf(product)).build()
        billing.queryProductDetailsAsync(query) { status, result -> activity.runOnUiThread {
            if (closed) return@runOnUiThread
            if (status.responseCode!=BillingClient.BillingResponseCode.OK) return@runOnUiThread reply.error("catalog",null,null)
            for (item in result.productDetailsList.filter { it.productId==id }) {
                if (sub) {
                    for (offer in item.subscriptionOfferDetails.orEmpty()) {
                        if(offer.offerId!=null) continue
                        val period=when(offer.basePlanId) { "mensal" -> "P1M"; "anual" -> "P1Y"; else -> continue }
                        val phase=offer.pricingPhases.pricingPhaseList.singleOrNull() ?: continue
                        if (phase.billingPeriod!=period || phase.recurrenceMode!=ProductDetails.RecurrenceMode.INFINITE_RECURRING) continue
                        prices[offer.basePlanId]=phase.formattedPrice
                        options[offer.basePlanId]=Pair(item,offer.offerToken)
                    }
                } else {
                    val offers=item.oneTimePurchaseOfferDetailsList
                    val offer=(if(offers.isNullOrEmpty()) item.oneTimePurchaseOfferDetails else offers.singleOrNull()) ?: continue
                    prices[id]=offer.formattedPrice
                    options[id]=Pair(item,offer.offerToken)
                }
            }
            if(sub) reply.success(prices) else catalog(reply,true,prices)
        } }
    }
    private fun owned(reply:MethodChannel.Result,sub:Boolean, rows:MutableList<Map<String,Any>>) {
        val query=QueryPurchasesParams.newBuilder().setProductType(kind(sub)).build()
        billing.queryPurchasesAsync(query) { status, purchases -> activity.runOnUiThread {
            if (closed) return@runOnUiThread
            if(status.responseCode!=BillingClient.BillingResponseCode.OK) return@runOnUiThread reply.error("owned",null,null)
            for (purchase in purchases) {
                val id=purchase.products.singleOrNull() ?: continue
                if(id!=subscription && id!=lifetime) continue
                rows.add(mapOf("id" to id,"token" to purchase.purchaseToken,
                    "pending" to (purchase.purchaseState!=Purchase.PurchaseState.PURCHASED)))
            }
            if(sub) reply.success(rows) else owned(reply,true,rows)
        } }
    }
    private fun buy(key:String?,account:String?,reply:MethodChannel.Result) {
        if(account==null || !account.matches(Regex("[0-9a-f]{64}"))) return reply.error("account",null,null)
        val (item,token)=options.remove(key) ?: return reply.error("offer",null,null)
        val details=BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(item)
        if(!token.isNullOrEmpty()) details.setOfferToken(token)
        val flow=BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(details.build()))
            .setObfuscatedAccountId(account).build()
        reply.success(billing.launchBillingFlow(activity,flow).responseCode)
    }
    fun detach() {
        closed=true
        channel.setMethodCallHandler(null)
        billing.endConnection()
        waiting.clear()
    }
}
