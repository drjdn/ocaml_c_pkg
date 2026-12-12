(* Calls in both directions between OCaml and C.  OCaml calls C stubs
   (defined in harness.c); C calls the functions registered below after
   caml_startup returns (see run_c_side_checks in harness.c). *)

open Check
let () = name := "callback (OCaml side)"

external c_add : int -> int -> int = "test_c_add"
external c_concat : string -> string -> string = "test_c_concat"
external c_make_list : int -> int list = "test_c_make_list"
external c_apply : (int -> int) -> int -> int = "test_c_apply"
external c_fail : string -> unit = "test_c_fail"
external c_sum_floats : float array -> float = "test_c_sum_floats"

let () =
  check "C stub with ints" (c_add 2 3 = 5);
  check "C stub allocating a string" (c_concat "foo" "bar" = "foobar");
  check "C stub building a list" (c_make_list 100_000 = List.init 100_000 Fun.id);
  check "C calls an OCaml closure" (c_apply (fun x -> x * x) 12 = 144);
  check "OCaml exception through C"
    (c_apply (fun _ -> raise Exit) 0 = -1);
  check "C raises Failure"
    (match c_fail "from C" with () -> false | exception Failure m -> m = "from C");
  check "C reads a float array" (c_sum_floats [| 1.5; 2.5; 3.0 |] = 7.0);
  (* stress: lots of C-side allocation interleaved with collections *)
  for _ = 1 to 20 do
    ignore (Sys.opaque_identity (c_make_list 10_000));
    Gc.minor ()
  done;
  check "C allocation under GC" (List.length (c_make_list 1000) = 1000)

let () =
  Callback.register "square" (fun x -> x * x);
  Callback.register "concat" (fun a b -> a ^ b);
  Callback.register "fail" (fun () -> failwith "boom");
  Callback.register "full_major" Gc.full_major;
  Callback.register "run_c_side_checks" ();
  finish ()
