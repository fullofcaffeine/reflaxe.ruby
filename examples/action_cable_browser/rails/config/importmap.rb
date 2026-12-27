pin "application"
pin "@rails/actioncable", to: "actioncable.esm.js"
pin "room/client", to: "room/client.js"
pin_all_from "app/javascript/room", under: "room"
