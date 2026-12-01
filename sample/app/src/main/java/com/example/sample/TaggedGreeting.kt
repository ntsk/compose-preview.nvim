package com.example.sample

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import com.example.lib.Tag

@Preview(name = "Uses a library module", showBackground = true)
@Composable
fun TaggedGreetingPreview() {
    SampleTheme {
        Surface(color = MaterialTheme.colorScheme.background) {
            Column(modifier = Modifier.padding(16.dp)) {
                Tag(text = "library")
                Greeting(name = Names.capitalize("module"))
            }
        }
    }
}
