(* The unix library: files, directories, errors, processes, pipes, sockets,
   select, time and the environment. *)

open Check
let () = name := "unix"

let tmpdir =
  Filename.concat (Filename.get_temp_dir_name ())
    (Printf.sprintf "ocaml_c_pkg_test_%d" (Unix.getpid ()))

let read_file path = In_channel.with_open_bin path In_channel.input_all

let () =
  Unix.mkdir tmpdir 0o755;
  let a = Filename.concat tmpdir "a.txt" and b = Filename.concat tmpdir "b.txt" in
  let text = "line one\nline two\n" in
  let fd = Unix.openfile a [ O_WRONLY; O_CREAT; O_TRUNC ] 0o644 in
  check "write" (Unix.write_substring fd text 0 (String.length text) = String.length text);
  Unix.close fd;
  check "stat size" ((Unix.stat a).st_size = String.length text);
  check "stat kind" ((Unix.lstat a).st_kind = S_REG);
  check "read back" (read_file a = text);
  let fd = Unix.openfile a [ O_RDONLY ] 0 in
  ignore (Unix.lseek fd 5 SEEK_SET);
  let buf = Bytes.create 3 in
  check "lseek/read" (Unix.read fd buf 0 3 = 3 && Bytes.to_string buf = "one");
  Unix.close fd;
  Unix.rename a b;
  check "rename" (Sys.file_exists b && not (Sys.file_exists a));
  Unix.chmod b 0o600;
  check "chmod" ((Unix.stat b).st_perm land 0o777 = 0o600);
  Unix.access b [ R_OK; W_OK ];
  if Unix.has_symlink () then begin
    let l = Filename.concat tmpdir "link" in
    Unix.symlink b l;
    check "symlink" ((Unix.lstat l).st_kind = S_LNK && Unix.readlink l = b);
    Unix.unlink l
  end;
  let d = Unix.opendir tmpdir in
  let rec entries acc =
    match Unix.readdir d with e -> entries (e :: acc) | exception End_of_file -> acc
  in
  let names = List.sort compare (entries []) in
  Unix.closedir d;
  check "readdir" (names = [ "."; ".."; "b.txt" ]);
  let cwd = Unix.getcwd () in
  Unix.chdir tmpdir;
  check "chdir/realpath" (Unix.realpath (Unix.getcwd ()) = Unix.realpath tmpdir);
  Unix.chdir cwd;
  Unix.unlink b;
  Unix.rmdir tmpdir;
  check "cleanup" (not (Sys.file_exists tmpdir));
  check "ENOENT"
    (match Unix.stat "/nonexistent/ocaml_c_pkg" with
    | _ -> false
    | exception Unix.Unix_error (ENOENT, "stat", _) -> true)

let () =
  (* fork, pipe and waitpid *)
  let r, w = Unix.pipe () in
  flush_all ();
  match Unix.fork () with
  | 0 ->
      Unix.close r;
      ignore (Unix.write_substring w "hello from child" 0 16);
      Unix._exit 3
  | pid ->
      Unix.close w;
      let buf = Bytes.create 64 in
      let n = Unix.read r buf 0 64 in
      Unix.close r;
      check "pipe from child" (Bytes.sub_string buf 0 n = "hello from child");
      check "waitpid exit code" (snd (Unix.waitpid [] pid) = WEXITED 3)

let () =
  let pid = Unix.create_process "sh" [| "sh"; "-c"; "exit 5" |] Unix.stdin Unix.stdout Unix.stderr in
  check "create_process" (snd (Unix.waitpid [] pid) = WEXITED 5);
  let ic = Unix.open_process_in "echo hello" in
  let line = input_line ic in
  check "open_process_in" (line = "hello" && Unix.close_process_in ic = WEXITED 0);
  check "system" (Unix.system "exit 2" = WEXITED 2)

let () =
  (* Unix-domain socket pair and select *)
  let a, b = Unix.socketpair PF_UNIX SOCK_STREAM 0 in
  check "select: nothing to read" (Unix.select [ b ] [] [] 0.05 = ([], [], []));
  ignore (Unix.write_substring a "ping" 0 4);
  check "select: readable" (match Unix.select [ b ] [] [] 1.0 with [ _ ], _, _ -> true | _ -> false);
  let buf = Bytes.create 4 in
  check "socketpair" (Unix.read b buf 0 4 = 4 && Bytes.to_string buf = "ping");
  Unix.close a;
  Unix.close b

let () =
  (* TCP over loopback *)
  let server = Unix.socket PF_INET SOCK_STREAM 0 in
  Unix.setsockopt server SO_REUSEADDR true;
  Unix.bind server (ADDR_INET (Unix.inet_addr_loopback, 0));
  Unix.listen server 1;
  let port = match Unix.getsockname server with ADDR_INET (_, p) -> p | _ -> 0 in
  check "bound port" (port > 0);
  let client = Unix.socket PF_INET SOCK_STREAM 0 in
  Unix.connect client (ADDR_INET (Unix.inet_addr_loopback, port));
  let conn, _ = Unix.accept server in
  ignore (Unix.send_substring client "over tcp" 0 8 []);
  let buf = Bytes.create 8 in
  check "tcp send/recv" (Unix.recv conn buf 0 8 [] = 8 && Bytes.to_string buf = "over tcp");
  List.iter Unix.close [ conn; client; server ];
  check "inet_addr_of_string"
    (Unix.string_of_inet_addr (Unix.inet_addr_of_string "127.0.0.1") = "127.0.0.1");
  check "gethostname" (Unix.gethostname () <> "")

let () =
  check "gettimeofday" (Unix.gettimeofday () > 1.6e9);
  let tm = Unix.gmtime 86400. in
  check "gmtime" (tm.tm_year = 70 && tm.tm_mon = 0 && tm.tm_mday = 2);
  let t0 = Unix.gettimeofday () in
  Unix.sleepf 0.02;
  check "sleepf" (Unix.gettimeofday () -. t0 >= 0.015);
  Unix.putenv "OCAML_C_PKG_TEST" "value";
  check "putenv/getenv" (Sys.getenv "OCAML_C_PKG_TEST" = "value");
  check "environment"
    (Array.exists (( = ) "OCAML_C_PKG_TEST=value") (Unix.environment ()));
  check "getpid/getppid" (Unix.getpid () > 0 && Unix.getppid () > 0)

let () = finish ()
