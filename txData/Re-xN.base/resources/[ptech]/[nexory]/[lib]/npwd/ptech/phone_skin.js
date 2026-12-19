(() => {
    if (typeof window.GetParentResourceName !== 'function') return;

    const stylesheet = document.createElement('link');
    stylesheet.rel = 'stylesheet';
    stylesheet.href = 'https://cfx-nui-ptech_nexory_phone/web/phone.css';
    let receivedUpdate = false;

    function setSkin(enabled) {
        if (enabled && !stylesheet.isConnected) {
            document.head.append(stylesheet);
        } else if (!enabled) {
            stylesheet.remove();
        }
    }

    window.addEventListener('message', ({ data }) => {
        if (data?.action !== 'ptech:phoneSkin' || typeof data.enabled !== 'boolean') return;
        receivedUpdate = true;
        setSkin(data.enabled);
    });

    fetch(`https://${window.GetParentResourceName()}/ptechGetPhoneSkin`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: '{}',
    })
        .then((response) => response.json())
        .then(({ enabled }) => {
            if (!receivedUpdate) setSkin(enabled === true);
        })
        .catch(() => {});
})();
