(* Effect handlers (new in OCaml 5): deep and shallow handlers, state,
   discontinue, unhandled effects, and many fibers. *)

open Check
open Effect
let () = name := "effects"

type _ Effect.t += Yield : int -> unit t | Get : int t | Put : int -> unit t

let collect f =
  let acc = ref [] in
  Deep.try_with f ()
    { effc =
        (fun (type a) (e : a t) ->
          match e with
          | Yield n ->
              Some (fun (k : (a, _) Deep.continuation) ->
                  acc := n :: !acc;
                  Deep.continue k ())
          | _ -> None) };
  List.rev !acc

let () =
  check "generator"
    (collect (fun () -> for i = 1 to 5 do perform (Yield i) done)
    = [ 1; 2; 3; 4; 5 ])

let run_state (init : int) f =
  let state = ref init in
  Deep.match_with f ()
    { retc = (fun x -> (x, !state));
      exnc = raise;
      effc =
        (fun (type a) (e : a t) ->
          match e with
          | Get -> Some (fun (k : (a, _) Deep.continuation) -> Deep.continue k !state)
          | Put n ->
              Some (fun (k : (a, _) Deep.continuation) ->
                  state := n;
                  Deep.continue k ())
          | _ -> None) }

let () =
  check "state"
    (run_state 10 (fun () ->
         let x = perform Get in
         perform (Put (x * 2));
         perform Get + 1)
    = (21, 20))

exception Cancel

let () =
  let r =
    Deep.try_with
      (fun () -> try perform (Yield 0); "resumed" with Cancel -> "cancelled")
      ()
      { effc =
          (fun (type a) (e : a t) ->
            match e with
            | Yield _ ->
                Some (fun (k : (a, _) Deep.continuation) -> Deep.discontinue k Cancel)
            | _ -> None) }
  in
  check "discontinue" (r = "cancelled");
  check "unhandled effect"
    (match perform Get with _ -> false | exception Unhandled _ -> true);
  check "exception through handler"
    (match collect (fun () -> perform (Yield 1); failwith "inner") with
    | _ -> false
    | exception Failure m -> m = "inner")

let shallow_gen () =
  let open Shallow in
  let rec loop : type r. (r, unit) continuation -> r -> int list -> int list =
   fun k v acc ->
    continue_with k v
      { retc = (fun () -> List.rev acc);
        exnc = raise;
        effc =
          (fun (type a) (e : a Effect.t) ->
            match e with
            | Yield n ->
                Some (fun (k : (a, unit) continuation) -> loop k () (n :: acc))
            | _ -> None) }
  in
  loop (fiber (fun () -> perform (Yield 1); perform (Yield 2); perform (Yield 3))) () []

let () =
  check "shallow handler" (shallow_gen () = [ 1; 2; 3 ]);
  (* nested handlers: inner handles Yield, outer handles Get *)
  check "nested handlers"
    (fst (run_state 5 (fun () -> collect (fun () -> perform (Yield (perform Get)))))
    = [ 5 ]);
  (* many fibers, so fiber stacks are allocated and freed repeatedly *)
  let total = ref 0 in
  for _ = 1 to 100_000 do
    List.iter (fun n -> total := !total + n) (collect (fun () -> perform (Yield 1)))
  done;
  check "100k fibers" (!total = 100_000);
  (* deep recursion inside a fiber makes its stack grow *)
  let rec depth n = if n = 0 then 0 else 1 + depth (n - 1) in
  check "deep recursion in fiber"
    (collect (fun () -> perform (Yield (depth 200_000))) = [ 200_000 ]);
  (* a continuation kept alive across a collection can still be resumed *)
  let suspended : (unit, unit) Deep.continuation option ref = ref None in
  let resumed = ref false in
  Deep.try_with
    (fun () -> perform (Yield 7); resumed := true)
    ()
    { effc =
        (fun (type a) (e : a t) ->
          match e with
          | Yield _ ->
              Some (fun (k : (a, unit) Deep.continuation) -> suspended := Some k)
          | _ -> None) };
  Gc.full_major ();
  (match !suspended with Some k -> Deep.continue k () | None -> ());
  check "gc with suspended continuation" !resumed

let () = finish ()
