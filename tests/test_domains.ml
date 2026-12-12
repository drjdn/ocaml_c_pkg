(* Domains (parallelism, new in OCaml 5): atomics, parallel allocation and
   GC, mutexes and condition variables, domain-local state, exceptions. *)

open Check
let () = name := "domains"

let n = 4

let () =
  let counter = Atomic.make 0 in
  let ds =
    List.init n (fun _ ->
        Domain.spawn (fun () -> for _ = 1 to 100_000 do Atomic.incr counter done))
  in
  List.iter Domain.join ds;
  check "atomic counter" (Atomic.get counter = n * 100_000);
  let a = Atomic.make 5 in
  check "compare_and_set" (Atomic.compare_and_set a 5 6 && not (Atomic.compare_and_set a 5 7));
  check "fetch_and_add" (Atomic.fetch_and_add a 10 = 6 && Atomic.get a = 16)

(* allocation-heavy work in every domain at once, with collections *)
let work seed =
  let l = List.init 200_000 (fun i -> (i * seed) mod 1000) in
  let t = Hashtbl.create 1000 in
  List.iter (fun x -> Hashtbl.replace t x (string_of_int x)) l;
  if seed = 2 then Gc.full_major ();
  List.fold_left (fun acc x -> acc + String.length (Hashtbl.find t x)) 0 l

let () =
  let expected = List.init n (fun i -> work (i + 1)) in
  let got =
    List.map Domain.join (List.init n (fun i -> Domain.spawn (fun () -> work (i + 1))))
  in
  check "parallel allocation" (got = expected)

(* producer/consumer with Mutex and Condition *)
let () =
  let q = Queue.create () and m = Mutex.create () and c = Condition.create () in
  let producer =
    Domain.spawn (fun () ->
        for i = 1 to 10_000 do
          Mutex.protect m (fun () -> Queue.push i q; Condition.signal c)
        done;
        Mutex.protect m (fun () -> Queue.push (-1) q; Condition.signal c))
  in
  let rec consume sum =
    Mutex.lock m;
    while Queue.is_empty q do Condition.wait c m done;
    let x = Queue.pop q in
    Mutex.unlock m;
    if x < 0 then sum else consume (sum + x)
  in
  let sum = consume 0 in
  Domain.join producer;
  check "mutex/condition" (sum = 10_000 * 10_001 / 2)

let () =
  check "exception through join"
    (match Domain.join (Domain.spawn (fun () -> raise Exit)) with
    | () -> false
    | exception Exit -> true);
  let key = Domain.DLS.new_key (fun () -> 0) in
  Domain.DLS.set key 1;
  let others =
    List.map Domain.join
      (List.init n (fun i ->
           Domain.spawn (fun () ->
               let before = Domain.DLS.get key in
               Domain.DLS.set key (i + 10);
               (before, Domain.DLS.get key))))
  in
  check "domain-local state"
    (others = List.init n (fun i -> (0, i + 10)) && Domain.DLS.get key = 1);
  check "domain ids differ"
    (Domain.join (Domain.spawn Domain.self) <> Domain.self ());
  (* repeated spawn/join reuses domain slots *)
  let total = ref 0 in
  for i = 1 to 50 do total := !total + Domain.join (Domain.spawn (fun () -> i)) done;
  check "50 spawn/join" (!total = 50 * 51 / 2);
  check "recommended_domain_count" (Domain.recommended_domain_count () >= 1)

let () = finish ()
