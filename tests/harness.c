/* C main for the test programs.  It starts the embedded OCaml program and
   reports an uncaught OCaml exception as a failure.  It also defines the C
   stubs used by test_callback.ml and, when that program asks for it, calls
   back into OCaml once caml_startup has returned. */

#include <stdio.h>
#include <string.h>
#include <caml/alloc.h>
#include <caml/callback.h>
#include <caml/fail.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>
#include <caml/printexc.h>

/* ---- C stubs called from OCaml ---------------------------------------- */

value test_c_add(value a, value b)
{
  return Val_long(Long_val(a) + Long_val(b));
}

value test_c_concat(value a, value b)
{
  CAMLparam2(a, b);
  CAMLlocal1(res);
  size_t la = caml_string_length(a), lb = caml_string_length(b);
  res = caml_alloc_string(la + lb);
  memcpy((char *)Bytes_val(res), String_val(a), la);
  memcpy((char *)Bytes_val(res) + la, String_val(b), lb);
  CAMLreturn(res);
}

/* Builds [0; 1; ...; n-1], allocating from C so the GC can run meanwhile. */
value test_c_make_list(value n)
{
  CAMLparam1(n);
  CAMLlocal2(list, cell);
  list = Val_emptylist;
  for (long i = Long_val(n) - 1; i >= 0; i--) {
    cell = caml_alloc(2, 0);
    Store_field(cell, 0, Val_long(i));
    Store_field(cell, 1, list);
    list = cell;
  }
  CAMLreturn(list);
}

/* Applies an OCaml closure; returns -1 if it raised. */
value test_c_apply(value f, value x)
{
  CAMLparam2(f, x);
  /* Not a CAMLlocal: an exception result must never be stored in a root. */
  value res = caml_callback_exn(f, x);
  if (Is_exception_result(res)) CAMLreturn(Val_long(-1));
  CAMLreturn(res);
}

value test_c_fail(value msg)
{
  caml_failwith(String_val(msg));
}

value test_c_sum_floats(value arr)
{
  CAMLparam1(arr);
  double sum = 0.0;
  for (mlsize_t i = 0; i < Wosize_val(arr) / Double_wosize; i++)
    sum += Double_flat_field(arr, i);
  CAMLreturn(caml_copy_double(sum));
}

/* ---- C calling OCaml after startup ------------------------------------ */

static int c_passed = 0, c_failed = 0;

static void c_check(const char *label, int ok)
{
  if (ok) c_passed++;
  else {
    c_failed++;
    printf("FAIL callback (C side): %s\n", label);
  }
}

static const value *named(const char *name)
{
  const value *v = caml_named_value(name);
  if (v == NULL) {
    printf("FAIL callback (C side): %s not registered\n", name);
    c_failed++;
  }
  return v;
}

static void run_c_side_checks(void)
{
  CAMLparam0();
  CAMLlocal3(s1, s2, res);
  static value kept = Val_unit;
  const value *square = named("square"), *concat = named("concat"),
              *fail = named("fail"), *full_major = named("full_major");
  if (!square || !concat || !fail || !full_major) CAMLreturn0;

  c_check("caml_callback",
          Long_val(caml_callback(*square, Val_long(7))) == 49);

  s1 = caml_copy_string("embedded ");
  s2 = caml_copy_string("OCaml");
  res = caml_callback2(*concat, s1, s2);
  c_check("caml_callback2 with strings",
          strcmp(String_val(res), "embedded OCaml") == 0);

  value r = caml_callback_exn(*fail, Val_unit); /* not rooted, see above */
  c_check("caml_callback_exn catches exception", Is_exception_result(r));
  if (Is_exception_result(r)) {
    char *msg = caml_format_exception(Extract_exception(r));
    c_check("exception message", strstr(msg, "boom") != NULL);
    caml_stat_free(msg);
  }

  /* a value held only by a global root must survive a full collection */
  caml_register_generational_global_root(&kept);
  caml_modify_generational_global_root(&kept, caml_copy_string("still here"));
  caml_callback(*full_major, Val_unit);
  c_check("global root survives GC", strcmp(String_val(kept), "still here") == 0);
  caml_remove_generational_global_root(&kept);

  printf("callback (C side): %d passed, %d failed\n", c_passed, c_failed);
  CAMLreturn0;
}

/* ---- main --------------------------------------------------------------- */

int main(int argc, char **argv)
{
  (void)argc;
  value res = caml_startup_exn(argv);
  if (Is_exception_result(res)) {
    char *msg = caml_format_exception(Extract_exception(res));
    fflush(stdout);
    fprintf(stderr, "uncaught OCaml exception: %s\n", msg);
    return 2;
  }
  if (caml_named_value("run_c_side_checks") != NULL) run_c_side_checks();
  fflush(stdout);
  caml_shutdown();
  return c_failed > 0 ? 1 : 0;
}
