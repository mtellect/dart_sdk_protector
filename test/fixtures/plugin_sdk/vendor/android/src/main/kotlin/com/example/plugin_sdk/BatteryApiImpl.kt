package com.example.plugin_sdk

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager

/// Native Android implementation of the Pigeon-generated `BatteryApi` interface.
class BatteryApiImpl(private val context: Context) : BatteryApi {
  override suspend fun getBatteryLevel(): Long {
    val intent = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
    return if (intent != null) {
      val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
      val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
      if (level < 0 || scale <= 0) -1 else (level * 100 / scale).toLong()
    } else {
      -1
    }
  }
}
