package dev.wordsmith.android

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

/**
 * Handles `ACTION_PROCESS_TEXT` (select text in any app -> "Check with Wordsmith")
 * and `ACTION_SEND` (share sheet) completely offline.
 */
class ShareCheckActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val incoming = intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString()
            ?: intent.getStringExtra(Intent.EXTRA_TEXT)
            ?: ""
        val isReadOnly = intent.getBooleanExtra(Intent.EXTRA_PROCESS_TEXT_READONLY, false)

        setContent {
            MaterialTheme {
                var draft by remember { mutableStateOf(incoming) }
                val issues = remember(draft) { WordsmithEngine.lint(draft) }
                Column(modifier = Modifier.fillMaxSize().padding(16.dp)) {
                    Text("Check with Wordsmith (100% Local)", style = MaterialTheme.typography.titleMedium)
                    Spacer(Modifier.height(10.dp))
                    OutlinedTextField(
                        value = draft,
                        onValueChange = { draft = it },
                        modifier = Modifier.fillMaxWidth().height(180.dp)
                    )
                    Spacer(Modifier.height(10.dp))
                    Text("${issues.size} issue(s) found")
                    Spacer(Modifier.height(12.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(
                            onClick = { draft = WordsmithEngine.applyAllFixes(draft, issues) },
                            enabled = issues.isNotEmpty()
                        ) {
                            Text("Fix All")
                        }
                        if (!isReadOnly) {
                            Button(onClick = {
                                val result = Intent().putExtra(Intent.EXTRA_PROCESS_TEXT, draft)
                                setResult(Activity.RESULT_OK, result)
                                finish()
                            }) {
                                Text("Replace")
                            }
                        }
                        OutlinedButton(onClick = { finish() }) {
                            Text("Close")
                        }
                    }
                }
            }
        }
    }
}
