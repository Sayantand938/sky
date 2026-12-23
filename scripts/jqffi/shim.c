/* jqffi shim — runs one jq filter over one JSON document entirely in
 * C, so Dart FFI only ever touches char* (jq's native API passes jv
 * structs by value, unions included — painful and fragile from FFI).
 *
 * Built into libjqffi.so together with statically linked libjq and
 * oniguruma, so the result depends only on system libraries
 * (libc, libm, libdl). See scripts/jqffi/build.sh for the exact
 * toolchain commands; prebuilt binaries live in scripts/jqffi/prebuilt/
 * and android/app/src/main/jniLibs/arm64-v8a/.
 *
 * Ownership contract (from jq's execute.c): the error callback must
 * jv_free() its jv argument. jv_dump_string() consumes its jv
 * argument and returns a new string jv that the caller must free.
 */
#include <stdlib.h>
#include <string.h>

#include <jq.h>
#include <jv.h>

/* ---- growing string buffer ---- */
typedef struct {
  char *buf;
  size_t len, cap;
} strbuf;

static void sb_init(strbuf *b) { b->buf = NULL; b->len = 0; b->cap = 0; }

static void sb_addn(strbuf *b, const char *s, size_t n) {
  if (b->len + n + 1 > b->cap) {
    size_t ncap = b->cap ? b->cap : 256;
    while (ncap < b->len + n + 1) ncap *= 2;
    b->buf = realloc(b->buf, ncap);
    b->cap = ncap;
  }
  memcpy(b->buf + b->len, s, n);
  b->len += n;
  b->buf[b->len] = '\0';
}

static void sb_add(strbuf *b, const char *s) { sb_addn(b, s, strlen(s)); }

/* Appends the message text of a jv (consuming it) to the buffer. */
static void sb_add_jv(strbuf *b, jv msg) {
  if (jv_get_kind(msg) == JV_KIND_STRING) {
    sb_add(b, jv_string_value(msg));
    jv_free(msg);
  } else {
    jv s = jv_dump_string(msg, 0); /* consumes msg */
    sb_add(b, jv_string_value(s));
    jv_free(s);
  }
}

/* jq reports compile errors through this callback; it owns `msg`. */
static void on_error(void *data, jv msg) {
  strbuf *eb = (strbuf *)data;
  sb_add_jv(eb, msg);
  sb_add(eb, "\n");
}

/*
 * Runs `filter` over `json` (one JSON document).
 *
 * Returns a malloc'd string with every result pretty-printed, one per
 * line (empty string when the filter yields nothing), or NULL on
 * error — in which case *err receives a malloc'd, human-readable
 * message. The caller frees both with jqffi_free().
 */
char *jqffi_run(const char *filter, const char *json, char **err) {
  strbuf errors, out;
  jq_state *jq;
  jv input, result;

  *err = NULL;
  sb_init(&errors);
  sb_init(&out);

  jq = jq_init();
  if (!jq) {
    *err = strdup("jq_init failed");
    return NULL;
  }
  jq_set_error_cb(jq, on_error, &errors);

  /* jq_compile returns jq->bc != NULL: 1 on success, 0 on failure
   * (NOT an error count — see execute.c). */
  if (!jq_compile(jq, filter)) {
    *err = errors.buf ? errors.buf : strdup("jq: compile failed");
    jq_teardown(&jq);
    return NULL;
  }
  free(errors.buf); /* compile clean; drop any warnings captured */

  input = jv_parse(json);
  if (!jv_is_valid(input)) {
    sb_init(&errors);
    sb_add_jv(&errors, jv_invalid_get_msg(input));
    *err = errors.buf ? errors.buf : strdup("invalid JSON input");
    jq_teardown(&jq);
    return NULL;
  }

  jq_start(jq, input, 0); /* consumes input */

  while (jv_is_valid(result = jq_next(jq))) {
    jv s = jv_dump_string(jv_copy(result), JV_PRINT_PRETTY);
    sb_add(&out, jv_string_value(s));
    sb_add(&out, "\n");
    jv_free(s);
    jv_free(result);
  }

  /* jv_invalid_has_msg and jv_invalid_get_msg both CONSUME their jv
   * argument (they jv_free it) — pass copies, free result once. */
  if (jv_invalid_has_msg(jv_copy(result))) {
    /* Runtime error (e.g. error("boom"), invalid paths): the filter
     * failed — report it instead of partial output, like the CLI
     * exiting non-zero. */
    jv msg = jv_invalid_get_msg(jv_copy(result)); /* consumes copy */
    sb_init(&errors);
    sb_add_jv(&errors, msg); /* consumes msg */
    *err = errors.buf ? errors.buf : strdup("jq: runtime error");
    free(out.buf);
    jv_free(result);
    jq_teardown(&jq);
    return NULL;
  }
  jv_free(result);
  jq_teardown(&jq);

  if (!out.buf) return strdup(""); /* no results */
  return out.buf;
}

/* Frees a string returned by jqffi_run (result or *err). */
void jqffi_free(void *p) { free(p); }
