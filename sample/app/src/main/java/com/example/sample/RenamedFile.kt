@file:JvmName("RenamedPreviews")

package com.example.sample

import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import com.example.lib.ThemePreviews

@Preview(name = "Renamed")
@Composable
fun RenamedGreetingPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Greeting(name = "Renamed", modifier = Modifier.padding(16.dp))
        }
    }
}

@ThemePreviews
@Composable
fun RenamedThemedGreetingPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Greeting(name = "Themed", modifier = Modifier.padding(16.dp))
        }
    }
}
