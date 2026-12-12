package com.runmast.quotle

import android.app.Application
import com.runmast.quotle.services.Reminders

class QuotleApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Reminders.createChannel(this)
    }
}
