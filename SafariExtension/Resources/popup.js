var titleInput = document.getElementById("note-title");
var readabilityInput = document.getElementById("readability");
var statusNode = document.getElementById("status");
var sendButtons = [
  document.getElementById("markdownify-url"),
  document.getElementById("markdownify-selection"),
  document.getElementById("select-section")
];

function setStatus(message) {
  if (!message) {
    statusNode.hidden = true;
    statusNode.textContent = "";
    return;
  }
  statusNode.hidden = false;
  statusNode.textContent = message;
}

function callAction(action, callback) {
  chrome.runtime.sendMessage({
    type: "popupAction",
    action: action,
    title: titleInput.value || "",
    readability: readabilityInput.checked ? "1" : "0"
  }, function (response) {
    callback(response || { ok: false, error: "No response from the extension." });
  });
}

function closePopupSoon() {
  setTimeout(function () {
    window.close();
  }, 40);
}

function bindAction(buttonId, action, closeAfter) {
  var button = document.getElementById(buttonId);
  button.addEventListener("click", function () {
    if (button.disabled) {
      return;
    }
    callAction(action, function (response) {
      if (!response.ok) {
        setStatus(response.error || "Could not send this page.");
        return;
      }
      if (closeAfter) {
        closePopupSoon();
      }
    });
  });
}

function loadReadability() {
  try {
    chrome.storage.local.get({ readability: false }, function (items) {
      if (chrome.runtime.lastError) {
        readabilityInput.checked = false;
        return;
      }
      readabilityInput.checked = !!items.readability;
    });
  } catch (e) {
    readabilityInput.checked = false;
  }
  readabilityInput.addEventListener("change", function () {
    try {
      chrome.storage.local.set({ readability: readabilityInput.checked }, function () {
        if (chrome.runtime.lastError) {
          readabilityInput.checked = false;
        }
      });
    } catch (e) {
      readabilityInput.checked = false;
    }
  });
}

function hostnameOf(url) {
  try {
    return new URL(url).hostname || "";
  } catch (e) {
    return "";
  }
}

/* Fill the title from the tab itself, with no round trip through the background
   worker or the page. Waking the worker and injecting the content script can take
   seconds in Safari, and the popup looked empty the whole time. */
function showTabTitle() {
  try {
    chrome.tabs.query({ active: true, currentWindow: true }, function (tabs) {
      var tab = tabs && tabs.length ? tabs[0] : null;
      if (chrome.runtime.lastError || !tab || !tab.title || titleInput.value) {
        return;
      }
      var shown = cleanNoteTitle(tab.title, siteNamesFor("", hostnameOf(tab.url)));
      titleInput.value = shown;
      titleInput._nvaltInitial = shown;
    });
  } catch (e) {
    // The page info request below still fills the title.
  }
}

function loadPage() {
  showTabTitle();
  callAction("getPageInfo", function (response) {
    if (!response.ok) {
      setStatus(response.error || "This page cannot be scripted.");
      sendButtons.forEach(function (button) {
        button.disabled = true;
      });
      return;
    }
    var names = siteNamesFor(response.ogSiteName, response.hostname);
    var cleaned = cleanNoteTitle(response.title || "", names);
    // Do not overwrite a title the user already started editing.
    if (!titleInput.value || titleInput.value === titleInput._nvaltInitial) {
      titleInput.value = cleaned;
    }
    document.getElementById("markdownify-selection").disabled = !response.hasSelection;
  });
}

bindAction("markdownify-url", "markdownifyUrl", true);
bindAction("markdownify-selection", "markdownifySelection", true);
bindAction("select-section", "selectSectionMode", true);
bindAction("zoom-in", "zoomIn", false);
bindAction("zoom-out", "zoomOut", false);
bindAction("fit-vertical", "fitVertical", false);
loadReadability();
loadPage();
