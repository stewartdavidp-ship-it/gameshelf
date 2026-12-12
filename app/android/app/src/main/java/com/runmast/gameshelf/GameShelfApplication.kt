package com.runmast.gameshelf

import android.app.Application
import com.runmast.gameshelf.services.Reminders

class GameShelfApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Reminders.createChannel(this)
    }
}
