const http = require("http");
const fs = require("fs");
const path = require("path");
const { WebSocketServer } = require("ws");

const server = http.createServer((req, res) => {
  const filePath = path.join(__dirname, "public", "index.html");
  fs.readFile(filePath, (err, data) => {
    if (err) {
      res.writeHead(404);
      return res.end("Not found");
    }
    res.writeHead(200, { "Content-Type": "text/html" });
    res.end(data);
  });
});

const wss = new WebSocketServer({ server });
const users = new Map();

wss.on("connection", (ws) => {
  ws.on("message", (raw) => {
    const msg = JSON.parse(raw);

    if (msg.type === "join") {
      users.set(ws, msg.username);
      broadcast({ type: "system", text: `${msg.username} se unió al chat` });
    }

    if (msg.type === "message") {
      broadcast({
        type: "message",
        username: users.get(ws),
        text: msg.text,
        time: new Date().toLocaleTimeString(),
      });
    }
  });

  ws.on("close", () => {
    const username = users.get(ws);
    users.delete(ws);
    if (username) broadcast({ type: "system", text: `${username} salió del chat` });
  });
});

function broadcast(data) {
  const payload = JSON.stringify(data);
  wss.clients.forEach((client) => {
    if (client.readyState === 1) client.send(payload);
  });
}

server.listen(3000, () => console.log("Servidor corriendo en http://localhost:3000"));
