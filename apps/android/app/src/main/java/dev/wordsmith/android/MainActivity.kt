package dev.wordsmith.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

private val Indigo = Color(0xFF4F46E5)
private val EmeraldBg = Color(0xFFECFDF5)
private val EmeraldText = Color(0xFF047857)
private val Muted = Color(0xFF6B7280)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme {
                WordsmithAndroidApp()
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WordsmithAndroidApp() {
    var selectedTab by remember { mutableIntStateOf(0) }
    var text by remember { mutableStateOf("Hi Dana, I think we has a solid plan, and the beta window is very very tight.") }
    var dictionary by remember { mutableStateOf(setOf("Wordsmith", "SQLCipher", "Kubernetes")) }
    var newWord by remember { mutableStateOf("") }
    val issues = remember(text, dictionary) { WordsmithEngine.lint(text, dictionary) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Wordsmith", fontWeight = FontWeight.SemiBold) },
                actions = {
                    Surface(
                        color = EmeraldBg,
                        shape = RoundedCornerShape(999.dp),
                        modifier = Modifier.padding(end = 12.dp)
                    ) {
                        Text(
                            text = "● Local · 0 bytes",
                            color = EmeraldText,
                            style = MaterialTheme.typography.labelSmall,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)
                        )
                    }
                }
            )
        },
        bottomBar = {
            NavigationBar {
                listOf("Check", "Packs", "Dictionary", "Privacy").forEachIndexed { idx, label ->
                    NavigationBarItem(
                        selected = selectedTab == idx,
                        onClick = { selectedTab = idx },
                        icon = { Text(label.take(1), fontWeight = FontWeight.Bold) },
                        label = { Text(label) }
                    )
                }
            }
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .padding(16.dp)
        ) {
            when (selectedTab) {
                0 -> {
                    OutlinedTextField(
                        value = text,
                        onValueChange = { text = it },
                        label = { Text("Paste or type text to check locally") },
                        modifier = Modifier.fillMaxWidth().height(160.dp)
                    )
                    Spacer(Modifier.height(12.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("${issues.size} issue(s) found", color = Muted)
                        Button(
                            onClick = { text = WordsmithEngine.applyAllFixes(text, issues) },
                            enabled = issues.isNotEmpty(),
                            colors = ButtonDefaults.buttonColors(containerColor = Indigo)
                        ) {
                            Text("Fix All")
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                    LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        items(issues) { issue ->
                            Card(
                                colors = CardDefaults.cardColors(containerColor = Color.White),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxWidth().padding(14.dp),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("${issue.category} · ${issue.ruleId}", color = Indigo, style = MaterialTheme.typography.labelSmall)
                                        Text(issue.message, style = MaterialTheme.typography.bodyMedium)
                                        Text("\"${issue.matched}\" → \"${issue.replacement}\"", fontFamily = FontFamily.Monospace, color = EmeraldText)
                                    }
                                    OutlinedButton(onClick = {
                                        text = text.replaceFirst(issue.matched, issue.replacement)
                                    }) {
                                        Text("Fix")
                                    }
                                }
                            }
                        }
                    }
                }
                1 -> {
                    Text("Included Rule Packs", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.height(8.dp))
                    listOf(
                        "General Prose (en)", "Casual & Concise", "Technical Docs",
                        "AI Prompt Optimizer", "Academic Writing", "Legal & Contracts",
                        "Executive / Formal", "Spanish (es)", "Mandarin Chinese (zh)",
                        "Hindi (hi)", "French (fr)"
                    ).forEach { pack ->
                        Text("• $pack", modifier = Modifier.padding(vertical = 4.dp))
                    }
                }
                2 -> {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        OutlinedTextField(
                            value = newWord,
                            onValueChange = { newWord = it },
                            label = { Text("Protect word or brand") },
                            modifier = Modifier.weight(1f)
                        )
                        Button(
                            onClick = {
                                val cleaned = newWord.trim()
                                if (cleaned.isNotEmpty()) {
                                    dictionary = dictionary + cleaned
                                    newWord = ""
                                }
                            },
                            colors = ButtonDefaults.buttonColors(containerColor = Indigo)
                        ) {
                            Text("Add")
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                    dictionary.forEach { word ->
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(word, fontFamily = FontFamily.Monospace)
                            OutlinedButton(onClick = { dictionary = dictionary - word }) {
                                Text("Remove")
                            }
                        }
                    }
                }
                else -> {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(EmeraldBg, RoundedCornerShape(12.dp))
                            .padding(16.dp)
                    ) {
                        Text("Zero INTERNET Permission", color = EmeraldText, fontWeight = FontWeight.SemiBold)
                        Spacer(Modifier.height(4.dp))
                        Text(
                            "This app declares no network permission in AndroidManifest.xml. All checks run strictly on your phone.",
                            color = EmeraldText
                        )
                    }
                    Spacer(Modifier.height(14.dp))
                    Text("Engine mode: ${if (WordsmithEngine.nativeLoaded) "Native Rust (libwtw_ffi.so)" else "Built-in Kotlin fallback"}", color = Muted)
                    Spacer(Modifier.height(8.dp))
                    Text("Always paused in: 1Password, Bitwarden, KeePass2Android, LastPass, Dashlane, Termux, and all password fields.", color = Muted)
                }
            }
        }
    }
}
