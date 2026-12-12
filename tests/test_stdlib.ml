(* Standard library: containers, sorting, formatting, strings, numbers,
   exceptions, laziness, objects, GADTs and Bigarray. *)

open Check
let () = name := "stdlib"

(* Hashtbl, Map, Set *)
module SM = Map.Make (String)
module IS = Set.Make (Int)

let () =
  let h = Hashtbl.create 16 in
  for i = 0 to 99_999 do Hashtbl.replace h i (i * i) done;
  check "hashtbl length" (Hashtbl.length h = 100_000);
  check "hashtbl find" (Hashtbl.find h 777 = 777 * 777);
  Hashtbl.remove h 777;
  check "hashtbl remove" (not (Hashtbl.mem h 777));
  let h2 = Hashtbl.create 1 in
  Hashtbl.add h2 "k" 1;
  Hashtbl.add h2 "k" 2;
  check "hashtbl find_all" (Hashtbl.find_all h2 "k" = [ 2; 1 ]);
  let m =
    List.fold_left (fun m (k, v) -> SM.add k v m) SM.empty
      [ ("b", 2); ("a", 1); ("c", 3) ]
  in
  check "map bindings" (SM.bindings m = [ ("a", 1); ("b", 2); ("c", 3) ]);
  (* 7919 is prime, so i * 7919 mod 1000 is a permutation of 0..999 *)
  let s = IS.of_list (List.init 1000 (fun i -> i * 7919 mod 1000)) in
  check "set cardinal" (IS.cardinal s = 1000);
  check "set min/max" (IS.min_elt s = 0 && IS.max_elt s = 999)

(* Sorting *)
let () =
  Random.init 42;
  let a = Array.init 200_000 (fun _ -> Random.int 1_000_000) in
  let sorted = List.sort compare (Array.to_list a) in
  Array.sort compare a;
  check "array sort = list sort" (Array.to_list a = sorted);
  let rec is_sorted = function
    | x :: (y :: _ as t) -> x <= y && is_sorted t
    | _ -> true
  in
  check "is sorted" (is_sorted sorted);
  check "stable sort"
    (List.stable_sort
       (fun (a, _) (b, _) -> compare a b)
       [ (1, "a"); (0, "b"); (1, "c") ]
    = [ (0, "b"); (1, "a"); (1, "c") ])

(* Printf, Format, Scanf *)
let () =
  check "sprintf"
    (Printf.sprintf "%d|%5s|%-5s|%x|%08.3f|%S|%c" 42 "ab" "cd" 255 3.14159
       "q\"" 'z'
    = "42|   ab|cd   |ff|0003.142|\"q\\\"\"|z");
  check "sprintf %e" (Printf.sprintf "%e" 1e10 = "1.000000e+10");
  check "format list"
    (Format.asprintf "@[%a@]"
       (Format.pp_print_list
          ~pp_sep:(fun f () -> Format.fprintf f ",@ ")
          Format.pp_print_int)
       [ 1; 2; 3 ]
    = "1, 2, 3");
  check "sscanf"
    (Scanf.sscanf "12 abc 3.5" "%d %s %f" (fun a b c -> (a, b, c))
    = (12, "abc", 3.5))

(* Strings, bytes, buffers, UTF-8 *)
let () =
  check "split_on_char"
    (String.split_on_char ',' "a,b,,c" = [ "a"; "b"; ""; "c" ]);
  check "concat" (String.concat "-" [ "x"; "y"; "z" ] = "x-y-z");
  check "uppercase" (String.uppercase_ascii "hello" = "HELLO");
  check "index_opt" (String.index_opt "hello" 'l' = Some 2);
  let b = Bytes.of_string "hello world" in
  Bytes.blit_string "WORLD" 0 b 6 5;
  check "bytes blit" (Bytes.to_string b = "hello WORLD");
  let buf = Buffer.create 16 in
  for i = 1 to 100_000 do Buffer.add_string buf (string_of_int i) done;
  check "buffer length" (Buffer.length buf = 488_895);
  let u = Buffer.create 8 in
  List.iter (Buffer.add_utf_8_uchar u)
    (List.map Uchar.of_int [ 0xE9; 0x20AC; 0x1F600 ]);
  let s = Buffer.contents u in
  check "utf-8 encode" (String.length s = 2 + 3 + 4);
  let rec count i n =
    if i >= String.length s then n
    else count (i + Uchar.utf_decode_length (String.get_utf_8_uchar s i)) (n + 1)
  in
  check "utf-8 decode" (count 0 0 = 3 && String.is_valid_utf_8 s)

(* Integers and floats *)
let () =
  check "int wraps" (max_int + 1 = min_int);
  check "int32 wraps" (Int32.add Int32.max_int 1l = Int32.min_int);
  check "int64 to_string" (Int64.to_string Int64.max_int = "9223372036854775807");
  check "int_of_string hex" (int_of_string "0x1F" = 31);
  check "float_of_string" (float_of_string "1e-3" = 0.001);
  check "string_of_float" (string_of_float 0.5 = "0.5");
  check "nan" (Float.is_nan (0. /. 0.) && Float.classify_float nan = FP_nan);
  check "sqrt" (Float.abs ((sqrt 2. *. sqrt 2.) -. 2.) < 1e-12);
  check "round" (Float.round 2.5 = 3. && Float.of_int (truncate (-2.7)) = -2.);
  let fa = Array.make 1000 0.25 in
  check "float array sum" (Array.fold_left ( +. ) 0. fa = 250.)

(* Exceptions raised by the runtime and by user code *)
exception Custom of int * string

let () =
  check "Division_by_zero"
    (match 1 / Sys.opaque_identity 0 with
    | _ -> false
    | exception Division_by_zero -> true);
  check "index out of bounds"
    (match (Sys.opaque_identity [| 1 |]).(5) with
    | _ -> false
    | exception Invalid_argument _ -> true);
  check "Not_found" (match List.assoc 3 [] with _ -> false | exception Not_found -> true);
  check "custom exception"
    (match raise (Custom (7, "seven")) with
    | _ -> false
    | exception Custom (7, "seven") -> true);
  let cleaned = ref false in
  raises "Fun.protect re-raises" (fun () ->
      Fun.protect ~finally:(fun () -> cleaned := true) (fun () -> failwith "x"));
  check "Fun.protect finally" !cleaned;
  check "Printexc.to_string"
    (Printexc.to_string (Failure "boom") = "Failure(\"boom\")")

(* Laziness and Seq *)
let () =
  let n = ref 0 in
  let l = lazy (incr n; 42) in
  check "lazy value" (Lazy.force l + Lazy.force l = 84);
  check "lazy forced once" (!n = 1);
  check "seq" (Seq.ints 0 |> Seq.take 5 |> List.of_seq = [ 0; 1; 2; 3; 4 ])

(* Objects and classes (method lookup goes through the runtime) *)
class counter init =
  object (self)
    val mutable n = init
    method get = n
    method incr = n <- n + 1; self#get
  end

class double_counter init =
  object
    inherit counter init as super
    method! incr = ignore (super#incr); super#incr
  end

let () =
  let c = new counter 10 in
  ignore c#incr;
  check "object method" (c#incr = 12);
  let d = new double_counter 0 in
  check "inheritance" (d#incr = 2);
  let get_all (l : < get : int ; .. > list) = List.map (fun o -> o#get) l in
  check "structural typing"
    (get_all [ (c :> < get : int >); (d :> < get : int >);
               object method get = 5 end ] = [ 12; 2; 5 ])

(* GADTs and first-class modules *)
type _ expr =
  | Int : int -> int expr
  | Bool : bool -> bool expr
  | Add : int expr * int expr -> int expr
  | Eq : int expr * int expr -> bool expr
  | If : bool expr * 'a expr * 'a expr -> 'a expr

let rec eval : type a. a expr -> a = function
  | Int n -> n
  | Bool b -> b
  | Add (a, b) -> eval a + eval b
  | Eq (a, b) -> eval a = eval b
  | If (c, t, e) -> if eval c then eval t else eval e

module type SHAPE = sig val area : float end

let () =
  check "gadt eval"
    (eval (If (Eq (Add (Int 2, Int 2), Int 4), Int 10, Int 20)) = 10);
  let shapes =
    [ (module struct let area = 2. end : SHAPE);
      (module struct let area = 3. end : SHAPE) ]
  in
  check "first-class modules"
    (List.fold_left (fun acc (module S : SHAPE) -> acc +. S.area) 0. shapes = 5.)

(* Bigarray *)
let () =
  let open Bigarray in
  let a = Array1.create float64 c_layout 1_000_000 in
  Array1.fill a 0.5;
  let sum = ref 0. in
  for i = 0 to Array1.dim a - 1 do sum := !sum +. a.{i} done;
  check "bigarray 1d" (!sum = 500_000.);
  let m = Array2.init int c_layout 3 4 (fun i j -> (i * 10) + j) in
  check "bigarray 2d" (m.{2, 3} = 23 && Array2.dim2 m = 4);
  let sub = Array1.sub (array1_of_genarray (genarray_of_array2 m |> fun g ->
    reshape g [| 12 |])) 4 4 in
  check "bigarray reshape/sub" (sub.{0} = 10 && sub.{3} = 13)

let () = finish ()
