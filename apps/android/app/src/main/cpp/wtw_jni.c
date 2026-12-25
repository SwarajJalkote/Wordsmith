#include <jni.h>
#include <pthread.h>
#include <stdlib.h>
#include "wtw_ffi.h"

/* Thread-safe singleton engine handle backed by libwtw_ffi.so (all 11 packs / 59 rules). */
static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;
static EngineHandle *g_engine = NULL;

static EngineHandle *ensure_engine(void) {
    if (g_engine == NULL) {
        g_engine = wtw_engine_new();
    }
    return g_engine;
}

static jstring to_jstring_and_free(JNIEnv *env, char *rust_json) {
    if (rust_json == NULL) {
        return (*env)->NewStringUTF(env, "{\"ok\":false,\"error\":\"null pointer from wtw-ffi\"}");
    }
    jstring result = (*env)->NewStringUTF(env, rust_json);
    wtw_string_free(rust_json);
    return result;
}

JNIEXPORT jstring JNICALL
Java_dev_wordsmith_android_WordsmithEngine_nativeVersion(JNIEnv *env, jobject thiz) {
    (void)thiz;
    return to_jstring_and_free(env, wtw_engine_version());
}

JNIEXPORT jstring JNICALL
Java_dev_wordsmith_android_WordsmithEngine_nativeListPacksJson(JNIEnv *env, jobject thiz) {
    (void)thiz;
    pthread_mutex_lock(&g_lock);
    EngineHandle *handle = ensure_engine();
    char *json = wtw_list_packs(handle);
    pthread_mutex_unlock(&g_lock);
    return to_jstring_and_free(env, json);
}

JNIEXPORT jstring JNICALL
Java_dev_wordsmith_android_WordsmithEngine_nativeLintAutoJson(
    JNIEnv *env,
    jobject thiz,
    jstring text,
    jstring language_override
) {
    (void)thiz;
    const char *c_text = (*env)->GetStringUTFChars(env, text, NULL);
    const char *c_lang = language_override != NULL
        ? (*env)->GetStringUTFChars(env, language_override, NULL)
        : NULL;

    pthread_mutex_lock(&g_lock);
    EngineHandle *handle = ensure_engine();
    char *json = wtw_lint_auto_language(handle, c_text, c_lang);
    pthread_mutex_unlock(&g_lock);

    if (c_lang != NULL) {
        (*env)->ReleaseStringUTFChars(env, language_override, c_lang);
    }
    (*env)->ReleaseStringUTFChars(env, text, c_text);
    return to_jstring_and_free(env, json);
}
