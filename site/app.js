const select = (selector) => document.querySelector(selector)
const dialog = select("dialog")
const field = select("input")
const results = select("#results")
let entries = []

function search() {
  const query = field.value.trim().toLowerCase()
  results.replaceChildren()
  const matches = entries.filter(([name, , body]) =>
    (name + " " + body).toLowerCase().includes(query),
  )
  const priority = ([name]) => Number(name.toLowerCase().includes(query))
  matches.sort((a, b) => priority(b) - priority(a))
  for (const [name, url] of matches.slice(0, 20)) {
    const item = document.createElement("a")
    item.href = url
    item.textContent = name
    item.onclick = () => dialog.close()
    results.append(item)
  }
  if (!matches.length) results.textContent = "No matching guides."
}

select("#find").onclick = async () => {
  dialog.showModal()
  field.focus()
  if (!entries.length) {
    results.textContent = "Loading guides…"
    try {
      const response = await fetch("search.json", { cache: "no-cache" })
      entries = await response.json()
    } catch {
      results.textContent = "Search is unavailable. Browse the guides from the navigation."
      return
    }
  }
  search()
}
select(".search button").onclick = () => dialog.close()
field.oninput = search
field.onkeydown = (event) => {
  if (event.key === "Enter") results.querySelector("a")?.click()
}
document.addEventListener("keydown", (event) => {
  if (event.key === "/" && !dialog.open && !event.metaKey && !event.ctrlKey) {
    event.preventDefault()
    select("#find").click()
  }
})
for (const block of document.querySelectorAll("pre")) {
  const button = document.createElement("button")
  const code = block.textContent
  button.textContent = "Copy"
  button.className = "copy"
  button.onclick = async () => {
    try {
      await navigator.clipboard.writeText(code)
      button.textContent = "Copied"
    } catch {
      button.textContent = "Select text to copy"
    }
    setTimeout(() => (button.textContent = "Copy"), 1800)
  }
  block.parentElement.append(button)
}
const tabs = document.querySelectorAll("[data-tab]")
const descriptions = [
  [
    select(".example h2")?.textContent,
    select(".example p")?.textContent,
    "application-guide.html#authentication",
    "Connect to AWS",
  ],
  [
    "Set up Rails",
    "Generate an initializer, then review which fields the application should load at boot.",
    "application-guide.html#rails",
    "Read the Rails guide",
  ],
  [
    "Validate offline",
    "Check the example YAML from the repository without reading any secrets from AWS.",
    "command-line.html",
    "Browse CLI commands",
  ],
]
tabs.forEach((tab, index) => {
  tab.onclick = () => {
    tabs.forEach((other) => {
      other.setAttribute("aria-pressed", other === tab)
      select("#" + other.dataset.tab).hidden = other !== tab
    })
    const [title, text, url, label] = descriptions[index]
    select(".example h2").textContent = title
    select(".example p").textContent = text
    select(".example a").href = url
    select(".example a").textContent = label + " →"
  }
})
const menu = select("#menu")
if (menu)
  menu.onclick = () => {
    const open = menu.getAttribute("aria-expanded") !== "true"
    menu.setAttribute("aria-expanded", open)
    menu.textContent = open ? "All guides −" : "All guides ＋"
  }

const install = select(".install")
if (install) {
  let reset
  install.onclick = async () => {
    const command = install.querySelector("code")
    const result = install.querySelector("output")
    clearTimeout(reset)
    try {
      await navigator.clipboard.writeText(command.textContent)
      result.textContent = "Copied!"
    } catch {
      const range = document.createRange()
      range.selectNodeContents(command)
      window.getSelection().removeAllRanges()
      window.getSelection().addRange(range)
      result.textContent = "Command selected"
    }
    reset = setTimeout(() => (result.textContent = ""), 2000)
  }
}
