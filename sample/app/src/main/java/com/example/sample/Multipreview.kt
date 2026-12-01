package com.example.sample

import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.tooling.preview.PreviewLightDark
import androidx.compose.ui.unit.dp
import com.example.lib.ThemePreviews

const val WIDE_PREVIEW_WIDTH = 480

@ThemePreviews
@PreviewLightDark
@Preview(name = "Wide", widthDp = WIDE_PREVIEW_WIDTH)
annotation class GreetingPreviews

@GreetingPreviews
@Composable
fun MultipreviewGreetingPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Greeting(name = "Multipreview", modifier = Modifier.padding(16.dp))
        }
    }
}

@Preview(name = "Plain")
@Composable
fun PlainGreetingPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Greeting(name = "Plain", modifier = Modifier.padding(16.dp))
        }
    }
}
