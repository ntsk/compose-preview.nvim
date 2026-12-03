package com.example.sample

import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.tooling.preview.PreviewParameter
import androidx.compose.ui.tooling.preview.PreviewParameterProvider
import androidx.compose.ui.unit.dp
import com.example.lib.ThemePreviews

@Preview(name = "Before the slot")
@Composable
fun BeforeSlotPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Greeting(name = "Before", modifier = Modifier.padding(16.dp))
        }
    }
}

@Composable
fun SlotCard(
    leadingIcon: @Composable (() -> Unit)? = null,
    trailingIcon: @Composable (() -> Unit)? = null,
) {
    Row(modifier = Modifier.padding(16.dp)) {
        leadingIcon?.invoke()
        Text(text = "Slot")
        trailingIcon?.invoke()
    }
}

@Preview(name = "After the slot")
@Composable
private fun SlotCardPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            SlotCard(leadingIcon = { Text(text = "* ") })
        }
    }
}

@ThemePreviews
@Composable
fun ThemedSlotCardPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            SlotCard()
        }
    }
}

private class SlotTitles : PreviewParameterProvider<String> {
    override val values = sequenceOf("Ada", "Grace")
}

@Preview(name = "Titles")
@Composable
fun SlotCardTitlesPreview(@PreviewParameter(SlotTitles::class) title: String) {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            SlotCard(trailingIcon = { Text(text = " $title") })
        }
    }
}
