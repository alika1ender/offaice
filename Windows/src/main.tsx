import { render } from "preact";
import { App } from "./App";
import "./style.css";

render(<App />, document.getElementById("app")!);

// Pinching zooms the office only. Zooming the whole page would blur it.
addEventListener("wheel", (event) => {
  if (event.ctrlKey && visualViewport!.scale === 1) event.preventDefault();
}, { passive: false });
