(* Garbage collector: minor/major/compaction, finalisers, weak pointers,
   ephemerons, large blocks and deep (growing) stacks. *)

open Check
let () = name := "gc"

let () =
  (* many short-lived allocations *)
  let r = ref [] in
  for i = 1 to 2_000_000 do r := [ i ] done;
  check "short-lived" (!r = [ 2_000_000 ]);
  check "minor collections happened" ((Gc.quick_stat ()).minor_collections > 0)

let () =
  (* long-lived data must survive collections and compaction intact *)
  let keep = Array.init 100_000 string_of_int in
  for _ = 1 to 5 do
    ignore (Sys.opaque_identity (Array.init 100_000 (fun i -> [ i; i ])));
    Gc.minor ();
    Gc.full_major ()
  done;
  Gc.compact ();
  let ok = ref true in
  Array.iteri (fun i s -> if s <> string_of_int i then ok := false) keep;
  check "survives collections and compaction" !ok

let () =
  let count = ref 0 in
  let make () =
    let r = ref 0 in
    Gc.finalise (fun _ -> incr count) r
  in
  for _ = 1 to 1000 do make () done;
  Gc.full_major ();
  Gc.full_major ();
  check "finalisers ran" (!count = 1000);
  let last = ref false in
  Gc.finalise_last (fun () -> last := true) (ref 0);
  Gc.full_major ();
  check "finalise_last ran" !last

let () =
  let w = Weak.create 2 in
  let kept = Bytes.make 10 'k' in
  Weak.set w 0 (Some (Bytes.make 10 'x'));
  Weak.set w 1 (Some kept);
  Gc.full_major ();
  check "weak: dead entry cleared" (Weak.get w 0 = None);
  check "weak: live entry kept"
    (match Weak.get w 1 with Some b -> b == kept | None -> false);
  ignore (Sys.opaque_identity kept)

module EH = Ephemeron.K1.Make (struct
  type t = int ref
  let equal = ( == )
  let hash = Hashtbl.hash
end)

let () =
  let h = EH.create 16 in
  let live = List.init 10 (fun i -> ref i) in
  List.iter (fun k -> EH.replace h k !k) live;
  for i = 100 to 199 do EH.replace h (ref i) i done;
  Gc.full_major ();
  EH.clean h;
  check "ephemerons: dead keys dropped" (EH.length h = 10);
  check "ephemerons: live keys kept"
    (List.for_all (fun k -> EH.find_opt h k = Some !k) live)

let () =
  (* large blocks go straight to the major heap *)
  let big = Array.make 5_000_000 1.0 in
  check "large float array" (Array.fold_left ( +. ) 0. big = 5_000_000.);
  let s = String.make 50_000_000 'a' in
  check "large string" (String.length s = 50_000_000 && s.[49_999_999] = 'a')

let () =
  let old = Gc.get () in
  Gc.set { old with space_overhead = 200 };
  check "Gc.set" ((Gc.get ()).space_overhead = 200);
  Gc.set old

let () =
  (* the bytecode stack grows on demand in OCaml 5 *)
  let rec depth n = if n = 0 then 0 else 1 + depth (n - 1) in
  check "deep recursion" (depth 1_000_000 = 1_000_000);
  let rec build n = if n = 0 then [] else n :: build (n - 1) in
  let l = build 500_000 in
  Gc.full_major ();
  check "deep structure" (List.length l = 500_000 && List.hd l = 500_000)

let () = finish ()
