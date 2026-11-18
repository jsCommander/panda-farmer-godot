"use strict";

(() => {
  const catalog = window.SFX_CATALOG;
  const storageKey = "panda-sfx-review-v1";
  const player = document.querySelector("#player");
  const volume = document.querySelector("#volume");
  const feedback = document.querySelector("#feedback");
  let choices = {};
  let filter = "all";
  let playbackGeneration = 0;
  let nextTimer;

  const escape = (value) => String(value).replace(/[&<>"']/g, (char) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[char]);

  try {
    const saved = JSON.parse(localStorage.getItem(storageKey) || "{}");
    for (const category of catalog.categories) {
      if (saved && ["A", "B", "C"].includes(saved[category.id])) {
        choices[category.id] = saved[category.id];
      }
    }
  } catch { /* File previews and private browsing may disable localStorage. */ }

  document.querySelector("#categories").innerHTML = catalog.categories.map((category, index) => `
    <section class="category" id="${category.id}" aria-labelledby="heading-${category.id}">
      <div class="category-heading">
        <div class="category-name"><span class="category-number">${String(index + 1).padStart(2, "0")}</span><h2 id="heading-${category.id}">${escape(category.title)}</h2></div>
        <button class="compare" type="button" data-compare="${category.id}" aria-label="Сравнить A, B, C: ${escape(category.title)}">A → B → C</button>
      </div>
      <p class="category-note">${escape(category.note)}</p>
      <div class="variants">${category.variants.map((variant) => {
        const source = catalog.sources[variant.source];
        return `<article class="variant" id="${category.id}-${variant.letter}">
          <div class="variant-top"><span class="letter">${variant.letter}</span><span class="duration">${variant.duration.toLocaleString("ru-RU", { maximumFractionDigits: 2 })} с · WAV</span></div>
          <h3>${escape(variant.title)}</h3><p class="description">${escape(variant.description)}</p>
          <button class="play" type="button" data-play="${category.id}" data-letter="${variant.letter}" aria-label="Слушать ${variant.letter}: ${escape(category.title)} — ${escape(variant.title)}">Слушать ${variant.letter}</button>
          <label class="choose"><input type="radio" name="${category.id}" value="${variant.letter}">Оставить ${variant.letter}</label>
          <div class="source"><a href="${escape(source.url)}" target="_blank" rel="noopener noreferrer">${escape(source.author)} · ${escape(source.title)}</a> · CC0<code>${escape(variant.file)}</code><div class="file-links"><a href="${encodeURI(variant.preview)}" download>Скачать WAV</a><a href="${encodeURI(variant.original)}" download>Оригинал</a></div></div>
        </article>`;
      }).join("")}</div>
    </section>`).join("");

  document.querySelector("#source-list").innerHTML = Object.values(catalog.sources).map((source) =>
    `<li><a href="${escape(source.url)}" target="_blank" rel="noopener noreferrer">${escape(source.title)}</a> — ${escape(source.author)}, CC0${source.mirror ? ` · <a href="${escape(source.mirror)}" target="_blank" rel="noopener noreferrer">зеркало загрузки</a>` : ""}</li>`
  ).join("");

  function selectedItems() {
    return catalog.categories.flatMap((category) => {
      const variant = category.variants.find((item) => item.letter === choices[category.id]);
      return variant ? [{ category, variant }] : [];
    });
  }

  function updateChoices() {
    const items = selectedItems();
    document.querySelector("#selection-count").textContent = `Выбрано ${items.length} / ${catalog.categories.length}`;
    document.querySelector("#selection-text").value = items.map(({ category, variant }) =>
      `${category.title}: ${variant.letter} — ${variant.title}`
    ).join("\n");
    document.querySelectorAll('input[type="radio"]').forEach((input) => {
      input.checked = choices[input.name] === input.value;
      input.closest(".variant").classList.toggle("chosen", input.checked);
    });
    document.querySelector("#copy").disabled = items.length === 0;
    document.querySelector("#export").disabled = items.length === 0;
    document.querySelector("#reset").disabled = items.length === 0;
  }

  function clearPlaying() {
    document.querySelectorAll(".playing").forEach((element) => element.classList.remove("playing"));
  }

  function stopPlayback() {
    playbackGeneration += 1;
    clearTimeout(nextTimer);
    player.onended = null;
    player.onerror = null;
    player.pause();
    if (player.readyState > 0) player.currentTime = 0;
    clearPlaying();
    document.querySelector("#playback-state").textContent = "Остановлено. Можно выбрать другой вариант.";
  }

  function playItems(items) {
    stopPlayback();
    const generation = playbackGeneration;
    let position = 0;
    function next() {
      if (generation !== playbackGeneration) return;
      clearPlaying();
      if (position >= items.length) {
        document.querySelector("#playback-state").textContent = items.length > 1 ? "Сравнение завершено: A → B → C." : "Прослушано. Повторить можно кнопкой на карточке или в плеере.";
        return;
      }
      const { category, variant } = items[position];
      const card = document.getElementById(`${category.id}-${variant.letter}`);
      card.classList.add("playing");
      document.querySelector("#now-playing").textContent = `${category.title} / ${variant.letter} — ${variant.title}`;
      document.querySelector("#playback-state").textContent = items.length > 1 ? `Сравнение ${position + 1} / ${items.length}. Между вариантами — пауза.` : "Один вариант. Выбор отмечается отдельно, кнопкой «Оставить».";
      player.onended = () => {
        if (generation !== playbackGeneration) return;
        clearPlaying();
        position += 1;
        nextTimer = setTimeout(next, 450);
      };
      const reportError = () => {
        if (generation !== playbackGeneration) return;
        clearPlaying();
        document.querySelector("#playback-state").textContent = "Не удалось воспроизвести. Попробуй кнопку Play в плеере или скачай WAV.";
      };
      player.onerror = reportError;
      player.src = variant.preview;
      player.play().catch(reportError);
    }
    next();
  }

  document.querySelector("#categories").addEventListener("click", (event) => {
    const button = event.target.closest("button");
    if (!button) return;
    const categoryId = button.dataset.play || button.dataset.compare;
    const category = catalog.categories.find((item) => item.id === categoryId);
    if (!category) return;
    const variants = button.dataset.compare ? category.variants : category.variants.filter((item) => item.letter === button.dataset.letter);
    playItems(variants.map((variant) => ({ category, variant })));
  });

  document.querySelector("#categories").addEventListener("change", (event) => {
    if (!event.target.matches('input[type="radio"]')) return;
    choices[event.target.name] = event.target.value;
    try {
      localStorage.setItem(storageKey, JSON.stringify(choices));
      feedback.textContent = "";
    } catch {
      feedback.textContent = "Браузер не разрешил сохранить выбор. Скопируй его или скачай JSON перед закрытием.";
    }
    updateChoices();
  });

  function filterCategories() {
    const query = document.querySelector("#search").value.trim().toLocaleLowerCase("ru-RU");
    let count = 0;
    for (const category of catalog.categories) {
      const text = JSON.stringify(category).toLocaleLowerCase("ru-RU");
      const visible = (filter === "all" || category.section === filter) && text.includes(query);
      document.getElementById(category.id).hidden = !visible;
      count += Number(visible);
    }
    document.querySelector("#empty").hidden = count > 0;
  }

  document.querySelectorAll("[data-filter]").forEach((button) => button.addEventListener("click", () => {
    filter = button.dataset.filter;
    document.querySelectorAll("[data-filter]").forEach((item) => item.setAttribute("aria-pressed", String(item === button)));
    filterCategories();
  }));
  document.querySelector("#search").addEventListener("input", filterCategories);
  document.querySelector("#stop").addEventListener("click", stopPlayback);
  volume.addEventListener("input", () => {
    player.volume = Number(volume.value) / 100;
  });
  player.addEventListener("volumechange", () => {
    volume.value = String(Math.round(player.volume * 100));
    document.querySelector("#volume-value").textContent = player.muted ? "Выкл." : `${volume.value}%`;
  });
  player.volume = Number(volume.value) / 100;

  document.querySelector("#copy").addEventListener("click", async () => {
    const text = document.querySelector("#selection-text");
    try {
      await navigator.clipboard.writeText(text.value);
      feedback.textContent = "Выбор скопирован — можно отправить в чат.";
    } catch {
      text.focus();
      text.select();
      feedback.textContent = "Текст выделен. Нажми ⌘C / Ctrl+C и отправь в чат.";
    }
  });

  document.querySelector("#export").addEventListener("click", () => {
    const result = {
      license: catalog.license,
      preview_processing: catalog.preview_processing,
      selections: selectedItems().map(({ category, variant }) => ({
        event: category.id, event_title: category.title, ...variant,
        source_details: catalog.sources[variant.source],
      })),
    };
    const url = URL.createObjectURL(new Blob([JSON.stringify(result, null, 2)], { type: "application/json" }));
    const link = document.createElement("a");
    link.href = url;
    link.download = "sfx-selection.json";
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
    feedback.textContent = "JSON с выбором, путями и источниками готов к скачиванию.";
  });

  document.querySelector("#reset").addEventListener("click", () => {
    if (!window.confirm("Сбросить все отмеченные варианты? Сами звуки останутся.")) return;
    choices = {};
    try { localStorage.removeItem(storageKey); } catch { /* No persisted state. */ }
    updateChoices();
    feedback.textContent = "Выбор сброшен.";
  });

  window.addEventListener("pagehide", stopPlayback);
  updateChoices();
})();
