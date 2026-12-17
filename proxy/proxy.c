// Defilade 日本語化mod の入口。
//
// ゲームは override.cfg を無効化した独自ビルドなので、ゲームが必ず読む GDExtension
// (libgodotsteam) の手前にこの DLL を同じ名前で置く。本物は libgodotsteam.orig.dll に
// 改名しておき、godotsteam_init をそのまま中継する。SCENE 段の初期化が終わったところで
// ProjectSettings に autoload を1行足し、DLL と同じ場所の ja_mod/ja_mod.gd を読ませる。
// 翻訳の中身は全部 GDScript 側にある(ここは入口だけ)。
#include <windows.h>
#include <stdio.h>
#include "gdextension_interface.h"

typedef GDExtensionBool (*InitFn)(GDExtensionInterfaceGetProcAddress, GDExtensionClassLibraryPtr, GDExtensionInitialization *);

static GDExtensionInterfaceGetProcAddress gpa;
static GDExtensionInitialization orig_init;
static wchar_t mod_dir[MAX_PATH];
static HMODULE self_module;

static void logf_(const char *fmt, ...) {
	wchar_t p[MAX_PATH];
	swprintf(p, MAX_PATH, L"%ls\\proxy.log", mod_dir);
	FILE *f = _wfopen(p, L"a");
	if (!f) return;
	va_list ap;
	va_start(ap, fmt);
	vfprintf(f, fmt, ap);
	va_end(ap);
	fputc('\n', f);
	fclose(f);
}

static void add_autoload(void) {
	wchar_t wscript[MAX_PATH];
	swprintf(wscript, MAX_PATH, L"%ls\\ja_mod.gd", mod_dir);
	if (GetFileAttributesW(wscript) == INVALID_FILE_ATTRIBUTES) {
		logf_("ja_mod.gd not found, skipped");
		return;
	}
	char script[MAX_PATH * 3] = "*";
	WideCharToMultiByte(CP_UTF8, 0, wscript, -1, script + 1, sizeof(script) - 1, NULL, NULL);
	for (char *c = script; *c; c++)
		if (*c == '\\') *c = '/';

	GDExtensionInterfaceStringNameNewWithUtf8Chars sn_new = (void *)gpa("string_name_new_with_utf8_chars");
	GDExtensionInterfaceStringNewWithUtf8Chars s_new = (void *)gpa("string_new_with_utf8_chars");
	GDExtensionInterfaceGlobalGetSingleton get_singleton = (void *)gpa("global_get_singleton");
	GDExtensionInterfaceClassdbGetMethodBind get_mb = (void *)gpa("classdb_get_method_bind");
	GDExtensionInterfaceObjectMethodBindPtrcall ptrcall = (void *)gpa("object_method_bind_ptrcall");
	GDExtensionInterfaceGetVariantFromTypeConstructor from_type = (void *)gpa("get_variant_from_type_constructor");
	GDExtensionInterfaceVariantDestroy v_destroy = (void *)gpa("variant_destroy");
	if (!sn_new || !s_new || !get_singleton || !get_mb || !ptrcall || !from_type || !v_destroy) {
		logf_("interface functions missing");
		return;
	}

	uint8_t cls[16] = {0}, meth[16] = {0};
	sn_new(cls, "ProjectSettings");
	sn_new(meth, "set_setting");
	GDExtensionObjectPtr ps = get_singleton(cls);
	GDExtensionMethodBindPtr mb = get_mb(cls, meth, 402577236);
	if (!ps || !mb) {
		logf_("ProjectSettings.set_setting not found (ps=%p mb=%p)", ps, mb);
		return;
	}

	uint8_t key[16] = {0}, val_s[16] = {0}, val[64] = {0};
	s_new(key, "autoload/JaMod");
	s_new(val_s, script);
	from_type(GDEXTENSION_VARIANT_TYPE_STRING)(val, val_s);
	GDExtensionConstTypePtr args[2] = {key, val};
	ptrcall(mb, ps, args, NULL);
	v_destroy(val);
	logf_("autoload registered: %s", script);
}

static void hook_initialize(void *userdata, GDExtensionInitializationLevel level) {
	if (orig_init.initialize) orig_init.initialize(orig_init.userdata, level);
	if (level == GDEXTENSION_INITIALIZATION_SCENE) add_autoload();
}

static void hook_deinitialize(void *userdata, GDExtensionInitializationLevel level) {
	if (orig_init.deinitialize) orig_init.deinitialize(orig_init.userdata, level);
}

__declspec(dllexport) GDExtensionBool godotsteam_init(GDExtensionInterfaceGetProcAddress p_gpa, GDExtensionClassLibraryPtr p_library, GDExtensionInitialization *r_init) {
	gpa = p_gpa;
	wchar_t self[MAX_PATH];
	GetModuleFileNameW(self_module, self, MAX_PATH);
	wchar_t *slash = wcsrchr(self, L'\\');
	if (slash) *slash = 0;
	swprintf(mod_dir, MAX_PATH, L"%ls\\ja_mod", self);

	wchar_t orig_path[MAX_PATH];
	swprintf(orig_path, MAX_PATH, L"%ls\\libgodotsteam.orig.dll", self);
	HMODULE h = LoadLibraryExW(orig_path, NULL, LOAD_WITH_ALTERED_SEARCH_PATH);
	InitFn real = h ? (InitFn)GetProcAddress(h, "godotsteam_init") : NULL;
	if (!real) {
		logf_("libgodotsteam.orig.dll could not be loaded (err %lu)", GetLastError());
		return 0;
	}
	GDExtensionBool ok = real(p_gpa, p_library, &orig_init);
	*r_init = orig_init;
	r_init->initialize = hook_initialize;
	r_init->deinitialize = hook_deinitialize;
	// SCENE より上で始まる拡張だと SCENE の呼び出しが来ないので、必ず SCENE 以下にする
	if (r_init->minimum_initialization_level > GDEXTENSION_INITIALIZATION_SCENE)
		r_init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
	return ok;
}

BOOL WINAPI DllMain(HINSTANCE inst, DWORD reason, LPVOID reserved) {
	if (reason == DLL_PROCESS_ATTACH) self_module = inst;
	return TRUE;
}
