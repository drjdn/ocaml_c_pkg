(* Minimal self-checking support shared by the test programs.  Checks are
   only made from the main domain.  [finish] prints a summary and exits with
   status 1 if anything failed; on success it returns, so that the C harness
   can carry on after caml_startup. *)

let name = ref "test"
let passed = ref 0
let failed = ref 0

let check label cond =
  if cond then incr passed
  else begin
    incr failed;
    Printf.printf "FAIL %s: %s\n%!" !name label
  end

let raises label f =
  check label (match f () with _ -> false | exception _ -> true)

let finish () =
  Printf.printf "%s: %d passed, %d failed\n%!" !name !passed !failed;
  if !failed > 0 then exit 1
