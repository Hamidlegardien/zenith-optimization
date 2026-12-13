// Copy buttons for the commands. Nothing else: no tracking, no third-party code.
document.querySelectorAll('[data-copy]').forEach((button) => {
  button.addEventListener('click', async () => {
    const text = document.getElementById(button.dataset.copy).textContent;
    try {
      await navigator.clipboard.writeText(text);
      button.textContent = 'Copié';
      button.classList.add('done');
      setTimeout(() => { button.textContent = 'Copier'; button.classList.remove('done'); }, 2000);
    } catch {
      window.getSelection().selectAllChildren(document.getElementById(button.dataset.copy));
    }
  });
});
