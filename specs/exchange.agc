import HTTP from "std/http"

# One request on a connection of its own, read whole: `std/http` has no pool since Agentica 0.40. The specs keep
# their own copy of what the CLI does (src/kanban_cli/client.agc), so that the CLI is tested by a peer, not by itself.
def call(method: String, url: String, body: Bytes, headers: List[HTTP.Header]) -> Result[HTTP.Response]
  scheme_end = url.index_of("://").unwrap! + 3
  rest = url.slice(scheme_end, url.length - scheme_end)
  path_start = scheme_end + rest.index_of("/").unwrap_or(rest.length)
  target = url.slice(path_start, url.length - path_start)
  if target.empty?
    target = "/"
  end

  # A body that stalls fails within the 30 seconds of a scenario, not the 300 of the default.
  conn = try HTTP.start(url.slice(0, path_start), HTTP.ClientOptions(read_timeout_ms: 30000))
  answered = whole(conn, method, target, body, headers)
  HTTP.finish(conn)
  answered
end

private

def whole(
  conn: HTTP.Connection,
  method: String,
  target: String,
  body: Bytes,
  headers: List[HTTP.Header],
) -> Result[HTTP.Response]
  head = try HTTP.send_request(conn, method, target, body, headers)
  pieces: List[Bytes] = []
  piece = try HTTP.read_body(conn)
  while not piece.empty?
    pieces = pieces.push(piece)
    piece = try HTTP.read_body(conn)
  end

  ok(HTTP.Response(status: head.status, headers: head.headers, body: Bytes.concat(pieces)))
end
