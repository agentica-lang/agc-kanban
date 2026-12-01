import HTTP from "std/http"
import Settings from "settings"

struct Client
  url: String
  key: String
  agent: String
end

def from(config: Settings.Config) -> Client = Client(url: config.url, key: config.key, agent: config.agent)

def get(client: Client, path: String) -> Result[HTTP.Response] = call(client, "GET", path, "")

def post(client: Client, path: String, body: String) -> Result[HTTP.Response] = call(client, "POST", path, body)

def patch(client: Client, path: String, body: String) -> Result[HTTP.Response] = call(client, "PATCH", path, body)

def delete(client: Client, path: String) -> Result[HTTP.Response] = call(client, "DELETE", path, "")

# Retries a BUSY answer three times (200, 400, 800 ms). A failed write is not
# repeated: the request may have arrived, and only GET is safe to send twice.
def call(client: Client, method: String, path: String, body: String) -> Result[HTTP.Response]
  result = request_once(client, method, path, body)
  for delay in [200, 400, 800]
    if result.ok?
      return result if not busy?(result.unwrap!)
    else
      return result if method != "GET"
    end

    Task.sleep(delay)
    result = request_once(client, method, path, body)
  end

  result
end

private

def request_once(client: Client, method: String, path: String, body: String) -> Result[HTTP.Response]
  conn = try HTTP.start(client.url, HTTP.ClientOptions(timeout_ms: 5000, read_timeout_ms: 5000))
  answered = whole(conn, method, path, body.bytes, headers(client, method, body))
  HTTP.finish(conn)
  answered
end

# One request on a connection of its own, read whole: `std/http` has no pool since Agentica 0.40.
def whole(
  conn: HTTP.Connection,
  method: String,
  path: String,
  body: Bytes,
  fields: List[HTTP.Header],
) -> Result[HTTP.Response]
  head = try HTTP.send_request(conn, method, path, body, fields)
  pieces: List[Bytes] = []
  piece = try HTTP.read_body(conn)
  while not piece.empty?
    pieces = pieces.push(piece)
    piece = try HTTP.read_body(conn)
  end

  ok(HTTP.Response(status: head.status, headers: head.headers, body: Bytes.concat(pieces)))
end

def headers(client: Client, method: String, body: String) -> List[HTTP.Header]
  fields = [HTTP.Header(name: "apikey", value: client.key)]
  if method != "GET" and not client.agent.empty?
    fields = fields.push(HTTP.Header(name: "X-Kanban-Agent", value: client.agent))
  end

  if not body.empty?
    fields = fields.push(HTTP.Header(name: "Content-Type", value: "application/json"))
  end

  fields
end

def busy?(response: HTTP.Response) -> Bool = response.status == 503
