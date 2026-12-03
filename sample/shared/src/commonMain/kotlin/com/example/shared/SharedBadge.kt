package com.example.shared

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.tooling.preview.PreviewLightDark
import androidx.compose.ui.unit.dp

@Composable
expect fun platformLabel(): String

@Composable
fun SharedBadge(modifier: Modifier = Modifier) {
    Text(text = platformLabel(), modifier = modifier.padding(16.dp))
}

@Preview(name = "Shared")
@PreviewLightDark
@Composable
fun SharedBadgePreview() {
    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) darkColorScheme() else lightColorScheme()) {
        Surface {
            SharedBadge()
        }
    }
}
