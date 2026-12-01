package com.example.lib

import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.tooling.preview.PreviewLightDark
import androidx.compose.ui.unit.dp

@Composable
fun Tag(text: String, modifier: Modifier = Modifier) {
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(50),
        color = MaterialTheme.colorScheme.secondaryContainer,
    ) {
        Text(
            text = stringResource(R.string.tag_format, TagText.normalize(text)),
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp),
            style = MaterialTheme.typography.labelLarge,
            color = MaterialTheme.colorScheme.onSecondaryContainer,
        )
    }
}

@PreviewLightDark
@Preview(name = "Long", widthDp = 120)
@Composable
private fun TagPreview() {
    MaterialTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Tag(text = "compose-preview", modifier = Modifier.padding(16.dp))
        }
    }
}

@ThemePreviews
@Composable
private fun TagThemePreview() {
    MaterialTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Tag(text = "multipreview", modifier = Modifier.padding(16.dp))
        }
    }
}
