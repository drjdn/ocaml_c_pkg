(* Marshalling: structured values, sharing, cycles, closures, channels,
   Bigarrays and malformed input. *)

open Check
let () = name := "marshal"

type tree = Leaf | Node of tree * int * tree
type record = { id : int; label : string; score : float; tags : string list }

let rec make_tree d = if d = 0 then Leaf else Node (make_tree (d - 1), d, make_tree (d - 1))
let roundtrip ?(flags = []) v = Marshal.from_string (Marshal.to_string v flags) 0

let () =
  let v =
    ( make_tree 12,
      [ { id = 1; label = "one"; score = 1.5; tags = [ "a"; "b" ] };
        { id = 2; label = "two"; score = nan; tags = [] } ],
      [| 1.0; 2.0; infinity |],
      (Int64.max_int, Int32.min_int, 'c', Some (Ok [ `A; `B 3 ])) )
  in
  let t, rs, fa, rest = roundtrip v in
  let t0, rs0, fa0, rest0 = v in
  check "tree" (t = t0);
  check "records" (List.map (fun r -> r.id, r.label, r.tags) rs
                   = List.map (fun r -> r.id, r.label, r.tags) rs0
                   && Float.is_nan (List.nth rs 1).score);
  check "float array" (fa = fa0);
  check "int64/int32/variants" (rest = rest0);
  let h = Hashtbl.create 10 in
  for i = 0 to 999 do Hashtbl.replace h (string_of_int i) i done;
  let h' : (string, int) Hashtbl.t = roundtrip h in
  check "hashtbl" (Hashtbl.length h' = 1000 && Hashtbl.find h' "500" = 500)

let () =
  let s = String.make 5 's' in
  let a, b = roundtrip (s, s) in
  check "sharing kept" (a == b);
  let a, b = roundtrip ~flags:[ No_sharing ] (s, s) in
  check "No_sharing" (a = b && a != b);
  let rec cyc = 1 :: 2 :: cyc in
  let c : int list = roundtrip cyc in
  check "cyclic list" (match c with 1 :: 2 :: rest -> rest == c | _ -> false)

let () =
  let k = 7 in
  let f : int -> int = roundtrip ~flags:[ Closures ] (fun x -> x * k) in
  check "closure" (f 6 = 42);
  check "closures rejected without flag"
    (match Marshal.to_string (fun x -> x + k) [] with
    | _ -> false
    | exception Invalid_argument _ -> true)

let () =
  let big = List.init 1_000_000 (fun i -> i) in
  check "1M element list" (roundtrip big = big);
  let data = List.init 10_000 (fun i -> string_of_int (i mod 10)) in
  let path = Filename.temp_file "ocaml_c_pkg" ".bin" in
  Out_channel.with_open_bin path (fun oc ->
      Marshal.to_channel oc data [];
      Marshal.to_channel oc (make_tree 5) []);
  let d, t =
    In_channel.with_open_bin path (fun ic ->
        let d : string list = Marshal.from_channel ic in
        let t : tree = Marshal.from_channel ic in
        (d, t))
  in
  Sys.remove path;
  check "channels" (d = data && t = make_tree 5);
  let bs = Marshal.to_bytes data [] in
  check "header/total_size" (Marshal.total_size bs 0 = Bytes.length bs)

let () =
  let open Bigarray in
  let a = Array1.init float64 c_layout 1000 float_of_int in
  let a' : (float, float64_elt, c_layout) Array1.t = roundtrip a in
  check "bigarray" (a' = a && a'.{999} = 999.);
  raises "malformed input" (fun () -> Marshal.from_string "this is not marshalled data" 0)

let () = finish ()
