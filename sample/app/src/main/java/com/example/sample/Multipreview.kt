package com.example.sample

import android.content.res.Configuration
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Devices
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.tooling.preview.PreviewLightDark
import androidx.compose.ui.tooling.preview.PreviewParameter
import androidx.compose.ui.tooling.preview.PreviewParameterProvider
import androidx.compose.ui.tooling.preview.Wallpapers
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

@Preview(
    name = "Everything",
    group = "attributes",
    widthDp = WIDE_PREVIEW_WIDTH,
    heightDp = 200,
    locale = "ja",
    fontScale = 1.5f,
    showBackground = true,
    backgroundColor = 0xFF112233,
    uiMode = Configuration.UI_MODE_NIGHT_YES or Configuration.UI_MODE_TYPE_NORMAL,
    device = Devices.PHONE,
    wallpaper = Wallpapers.BLUE_DOMINATED_EXAMPLE,
)
annotation class EveryAttributePreview

@EveryAttributePreview
@Composable
fun EveryAttributeGreetingPreview() {
    SampleTheme {
        Greeting(name = "Attributes", modifier = Modifier.padding(16.dp))
    }
}

@ThemePreviews
@Preview(name = "Theme light")
annotation class RepeatedPreviews

@RepeatedPreviews
@Composable
fun RepeatedGreetingPreview() {
    SampleTheme {
        Greeting(name = "Repeated", modifier = Modifier.padding(16.dp))
    }
}

@ThemePreviews
@Preview(name = "Direct")
@Composable
fun DirectAndThemedGreetingPreview() {
    SampleTheme {
        Greeting(name = "Direct", modifier = Modifier.padding(16.dp))
    }
}

private class MultipreviewNames : PreviewParameterProvider<String> {
    override val values = sequenceOf("Ada", "Grace")
}

@ThemePreviews
@Composable
fun ParameterGreetingPreview(@PreviewParameter(MultipreviewNames::class) name: String) {
    SampleTheme {
        Greeting(name = name, modifier = Modifier.padding(16.dp))
    }
}
