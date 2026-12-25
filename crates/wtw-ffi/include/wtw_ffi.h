#ifndef WTW_FFI_H
#define WTW_FFI_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct EngineHandle EngineHandle;

/* Lifecycle & Metadata */
void wtw_string_free(char *ptr);
char *wtw_engine_version(void);
EngineHandle *wtw_engine_new(void);
EngineHandle *wtw_engine_new_with_config_dir(const char *config_dir);
void wtw_engine_free(EngineHandle *handle);

/* Linting */
char *wtw_lint(EngineHandle *handle, const char *text, const char *pack_ids_json);
char *wtw_lint_for_app(EngineHandle *handle, const char *text, const char *bundle_id);
char *wtw_lint_auto_language(EngineHandle *handle, const char *text, const char *language_override);

/* Packs & Rules */
char *wtw_list_packs(EngineHandle *handle);
char *wtw_list_rules(EngineHandle *handle, const char *pack_id);
char *wtw_set_pack_enabled(EngineHandle *handle, const char *pack_id, bool enabled);
char *wtw_set_rule_enabled(EngineHandle *handle, const char *rule_id, bool enabled);
char *wtw_import_pack_toml(EngineHandle *handle, const char *toml_str, const char *source);

/* Config (macos.toml) */
char *wtw_get_config(EngineHandle *handle);
char *wtw_set_config(EngineHandle *handle, const char *config_json);

/* Custom Dictionary (dictionary.toml) */
char *wtw_dictionary_list(EngineHandle *handle);
char *wtw_dictionary_stats(EngineHandle *handle);
char *wtw_dictionary_add(EngineHandle *handle, const char *entry_json);
char *wtw_dictionary_remove(EngineHandle *handle, const char *entry_id);
char *wtw_dictionary_export_toml(EngineHandle *handle);
char *wtw_dictionary_import_toml(EngineHandle *handle, const char *toml_str);
char *wtw_dictionary_export_text(EngineHandle *handle);
char *wtw_dictionary_import_text(EngineHandle *handle, const char *text);

/* Telemetry / Overview (stats.json) */
char *wtw_telemetry_snapshot(EngineHandle *handle, uint32_t top_rules_limit);
char *wtw_record_suggestion_shown(EngineHandle *handle, uint64_t count);
char *wtw_record_suggestion_accepted(EngineHandle *handle, uint64_t count);
char *wtw_record_dismissed_term(EngineHandle *handle, const char *term);

#ifdef __cplusplus
}
#endif

#endif /* WTW_FFI_H */
