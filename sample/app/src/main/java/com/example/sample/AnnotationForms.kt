package com.example.sample

import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview as Shown
import androidx.compose.ui.unit.dp
import com.example.lib.ThemePreviews as Themes

@[Composable Shown(name = "Bracketed")]
fun BracketedGreetingPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Greeting(name = "Bracketed", modifier = Modifier.padding(16.dp))
        }
    }
}

@[Themes Composable]
fun BracketedThemedGreetingPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Greeting(name = "Themed", modifier = Modifier.padding(16.dp))
        }
    }
}

@Shown(name = "Aliased")
@Composable
fun AliasedGreetingPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Greeting(name = "Aliased", modifier = Modifier.padding(16.dp))
        }
    }
}
