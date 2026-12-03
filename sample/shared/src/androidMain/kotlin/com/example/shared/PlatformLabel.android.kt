package com.example.shared

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource

@Composable
actual fun platformLabel(): String = stringResource(R.string.shared_platform)
