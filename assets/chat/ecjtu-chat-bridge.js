(function () {
  'use strict';
  let closed = false;
  let visible = false;
  let nativeMedia = false;
  const historyRequests = new Map();
  let connectionGeneration = 0;
  const mediaTimers = new Set();
  const receivedIds = new Set();
  const recalledIds = new Set();
  const readIds = new Set();
  const readingIds = new Set();
  const pendingReceipts = new Map();
  function bounded(map, key, value, limit = 500) {
    map.set(key, value);
    while (map.size > limit) map.delete(map.keys().next().value);
  }
  function emit(data) {
    if (closed) return;
    window.flutter_inappwebview.callHandler('ecjtuChatEvent', data);
  }
  function reason(error) {
    return String(error && (error.message || error.type) || '网络连接异常');
  }
  function terminalError(error) {
    const codes = websdk.statusCode || {};
    return ['WEBIM_CONNCTION_USER_LOGIN_ANOTHER_DEVICE', 'WEBIM_CONNCTION_USER_KICKED_BY_OTHER_DEVICE',
      'WEBIM_CONNCTION_USER_KICKED_BY_CHANGE_PASSWORD', 'WEBIM_CONNCTION_USER_REMOVED']
      .some(key => codes[key] !== undefined && error?.type === codes[key]);
  }
  function connectionError(error) {
    const codes = websdk.statusCode || {};
    const deviceConflict = ['WEBIM_CONNCTION_USER_LOGIN_ANOTHER_DEVICE',
      'WEBIM_CONNCTION_USER_KICKED_BY_OTHER_DEVICE'].some(key =>
        codes[key] !== undefined && error?.type === codes[key]);
    const authentication = ['WEBIM_TOKEN_EXPIRED', 'WEBIM_CONNCTION_TOKEN_NOT_ASSIGN_ERROR',
      'WEBIM_CONNCTION_AUTH_ERROR', 'USER_NOT_FOUND'].some(function (key) {
        return codes[key] !== undefined && error && error.type === codes[key];
      }) || /auth|token|password|401|403/i.test(reason(error));
    const terminal = ['WEBIM_CONNCTION_USER_LOGIN_ANOTHER_DEVICE', 'WEBIM_CONNCTION_USER_KICKED_BY_OTHER_DEVICE',
      'WEBIM_CONNCTION_USER_KICKED_BY_CHANGE_PASSWORD', 'WEBIM_CONNCTION_USER_REMOVED'].some(key => codes[key] !== undefined && error?.type === codes[key]);
    emit({type: 'error', message: deviceConflict ? '账号已在另一设备登录，当前聊天连接已断开' :
      terminal ? '聊天登录状态已失效，请重新连接' : reason(error),
      deviceConflict: deviceConflict, authentication: !deviceConflict && (authentication || terminal)});
  }
  const conn = new websdk.connection({appKey: 'local#sample', https: true, delivery: true});
  const outgoing = new Map();
  const attachments = new Map();
  const mediaLoading = new Set();
  const mediaQueue = new Map();
  const imageLookups = new Map();
  let profile = {};
  let activePeer = '';
  function exactId(value) { return typeof value === 'number' && !Number.isSafeInteger(value) ? '' : String(value || ''); }
  function normalized(message) {
    const type = recalledIds.has(exactId(message.id)) ? 'txt' : message.type || 'txt';
    return {id: exactId(message.id), from: message.from, to: message.to,
      contentType: type, msg: recalledIds.has(exactId(message.id)) ? '[消息已撤回]' : type === 'txt' ? message.msg || '' : type === 'img' ? '[图片]' :
        ({audio:'[语音]',video:'[视频]',file:'[文件]',loc:'[位置]',custom:'[消息]'}[type] || '[消息]'),
      time: Number(message.time || 0), isRead: message.isRead === true, isDelivered: message.isDelivered === true};
  }
  // A restored chat can contain older messages than the current roaming page.
  // Query only image metadata around the original message and match by exact ID.
  async function restoreImage(peer, id, time) {
    const generation = connectionGeneration;
    const day = 86400000;
    const start = Math.floor(time / day) * day;
    const key = JSON.stringify([generation, peer, start]);
    let cursor;
    const seen = new Set();
    while (!closed && visible && peer === activePeer &&
           generation === connectionGeneration && !recalledIds.has(id)) {
      const pageKey = key + ':' + String(cursor);
      let task = imageLookups.get(pageKey);
      if (!task) {
        task = (async function () {
          let timer;
          try {
            const result = await Promise.race([
              conn.getHistoryMessages({targetId: peer, chatType: 'singleChat',
                pageSize: 30, cursor: cursor,
                searchOptions: {msgTypes: ['img'], startTime: Math.max(0, start - 60000), endTime: start + day + 60000}}),
              new Promise((_, reject) => { timer = setTimeout(() => reject(new Error('timeout')), 15000); })
            ]);
            if (closed || generation !== connectionGeneration || peer !== activePeer || !visible) return;
            const items = result?.messages || [];
            items.forEach(retainImage);
            return !result?.isLast && items.length ? result?.cursor : null;
          } finally { clearTimeout(timer); }
        })();
        imageLookups.set(pageKey, task);
        const remove = () => { if (imageLookups.get(pageKey) === task) imageLookups.delete(pageKey); };
        task.then(remove, remove);
      }
      cursor = await task;
      if (!visible || closed || peer !== activePeer || generation !== connectionGeneration || recalledIds.has(id)) return;
      const match = attachments.get(id);
      if (match) return match;
      if (!cursor || cursor === '-1' || seen.has(cursor)) return;
      seen.add(cursor);
    }
  }
  function media(message) {
    const id = exactId(message.id);
    if (closed || !id || mediaLoading.has(id)) return;
    if (mediaLoading.size >= 3) { bounded(mediaQueue, id, message, 100); return; }
    if (message.lookupPeer) {
      const peer = message.lookupPeer;
      const generation = connectionGeneration;
      mediaLoading.add(id);
      const complete = (found, reason) => {
        mediaLoading.delete(id);
        if (!closed && visible && peer === activePeer &&
            generation === connectionGeneration && !recalledIds.has(id)) {
          if (found) media(found);
          else emit({type: 'mediaError', id: id, reason: reason});
        }
        pumpMedia();
      };
      restoreImage(peer, id, message.time).then(
        found => complete(found, 'missing'), () => complete(null, 'network'));
      return;
    }
    let url;
    let secret;
    try {
      url = new URL(message.originalImageUrl || message.url);
      if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password || url.port ||
          !(url.hostname === 'easemob.com' || url.hostname.endsWith('.easemob.com')) ||
          !/^\/local\/sample\/chatfiles\/[^/]+$/.test(url.pathname)) {
        throw new Error('图片地址无效');
      }
      url.protocol = 'https:';
      secret = message.secret || url.searchParams.get('share-secret') || '';
      url.search = '';
      url.hash = '';
    } catch (_) { emit({type: 'mediaError', id: id}); pumpMedia(); return; }
    mediaLoading.add(id);
    let settled = false;
    const timeout = setTimeout(failed, 25000);
    mediaTimers.add(timeout);
    function finish(event) {
      if (settled) return;
      settled = true;
      clearTimeout(timeout);
      mediaTimers.delete(timeout);
      mediaLoading.delete(id);
      if (event && !recalledIds.has(id)) emit(event);
      pumpMedia();
    }
    function failed() { finish({type: 'mediaError', id: id}); }
    function sdkDownload() {
      if (settled || closed) return;
      try {
        websdk.utils.download.call(conn, {
          url: url.href, secret: secret,
          onFileDownloadComplete: function (blob) {
            if (settled || closed) return;
            if (!(blob instanceof Blob) || !blob.size || blob.size > 20 * 1024 * 1024) { failed(); return; }
            const reader = new FileReader();
            reader.onerror = failed;
            reader.onload = function () {
              const data = String(reader.result).split(',')[1];
              if (data) finish({type: 'media', id: id, base64: data});
              else failed();
            };
            reader.readAsDataURL(blob);
          },
          onFileDownloadError: failed
        });
      } catch (_) { failed(); }
    }
    const token = conn.context?.accessToken;
    if (nativeMedia && token) {
      window.flutter_inappwebview.callHandler('ecjtuChatDownload', {
        id: id, url: url.href, secret: secret, token: token
      }).then(function (result) {
        if (result?.ok) finish();
        else if (result?.retryWithSdk) sdkDownload();
        else failed();
      }).catch(failed);
    } else {
      sdkDownload();
    }
  }
  function pumpMedia() {
    if (closed || !mediaQueue.size || mediaLoading.size >= 3) return;
    const [id, message] = mediaQueue.entries().next().value;
    mediaQueue.delete(id); media(message);
  }
  function retainImage(message) {
    if (message.type !== 'img' || recalledIds.has(exactId(message.id))) return;
    const id = exactId(message.id);
    if (!id) return;
    attachments.delete(id);
    bounded(attachments, id, message, 200);
  }
  function read(message) {
    if (closed || !visible || !message.id || message.from !== activePeer || readIds.has(String(message.id)) || readingIds.has(String(message.id))) return;
    const ack = websdk.message.create({type: 'read', chatType: 'singleChat', to: message.from, id: message.id});
    readingIds.add(String(message.id));
    conn.send(ack).then(function () {
      if (closed) return;
      readIds.add(String(message.id));
      if (readIds.size > 1000) readIds.delete(readIds.values().next().value);
    }).catch(function () {}).finally(function () { readingIds.delete(String(message.id)); });
  }
  function received(message) {
    if (closed || (message.chatType && message.chatType !== 'singleChat')) return;
    const id = exactId(message.id);
    if (!id) { emit({type: 'operationError', message: '聊天消息编号无效，请重新读取'}); return; }
    if (receivedIds.has(id)) return;
    if (id) { receivedIds.add(id); if (receivedIds.size > 2000) receivedIds.delete(receivedIds.values().next().value); }
    retainImage(message);
    emit(Object.assign({type: 'received'}, normalized(message)));
  }
  function receipt(message, isRead) {
    if (closed) return;
    const id = exactId(message.mid);
    if (!id) return;
    bounded(pendingReceipts, id, isRead || pendingReceipts.get(id) === true);
    emit({type: 'receipt', serverId: id, from: message.from, read: pendingReceipts.get(id)});
  }
  conn.addEventHandler('ecjtu-desktop', {
    onConnected: connected,
    onReconnecting: function () { connectedOnce = false; ++connectionGeneration; historyRequests.clear(); emit({type: 'reconnecting'}); },
    onTokenExpired: function () { connectionError({message: '聊天登录已失效，请重新连接', type: websdk.statusCode && websdk.statusCode.WEBIM_TOKEN_EXPIRED}); },
    onDisconnected: function (error) { connectedOnce = false; ++connectionGeneration; historyRequests.clear(); if (loginPending && !terminalError(error)) return; connectionError(error || {message: '聊天连接已断开'}); },
    onError: function (error) {
      // REST failures also reach this global hook; the request's promise owns
      // its error. A live socket must not be marked disconnected by that copy.
      if (!terminalError(error) &&
          (loginPending || (conn.isOpened && conn.isOpened()))) return;
      connectionError(error);
    },
    onTextMessage: received,
    onImageMessage: received,
    onAudioMessage: received,
    onVideoMessage: received,
    onFileMessage: received,
    onLocationMessage: received,
    onCustomMessage: received,
    onRecallMessage: function (message) {
      if (closed) return;
      const id = exactId(message.mid);
      if (!id) return;
      recalledIds.add(id); if (recalledIds.size > 1000) recalledIds.delete(recalledIds.values().next().value);
      attachments.delete(id); mediaQueue.delete(id);
      emit({type: 'recalled', serverId: id, from: message.from, to: message.to});
    },
    onDeliveredMessage: function (message) { receipt(message, false); },
    onReadMessage: function (message) { receipt(message, true); },
    // This callback contains the exact local-to-server ID pair; send() only returns a boolean result.
    onReceivedMessage: function (message) {
      const item = outgoing.get(String(message.id));
      if (!item || !exactId(message.mid)) return;
      emit({type: 'sent', requestId: item.requestId, peer: item.peer,
        localId: String(message.id), serverId: exactId(message.mid)});
      if (item.message.type === 'img') {
        const image = {id: String(message.mid), type: 'img', url: item.message.url,
          originalImageUrl: item.message.originalImageUrl, secret: item.message.secret};
        bounded(attachments, image.id, image, 200);
      }
      const receiptState = pendingReceipts.get(String(message.mid));
      if (receiptState !== undefined) receipt({mid: message.mid, from: item.peer}, receiptState);
      outgoing.delete(String(message.id));
    }
  });
  function ext() {
    return {user_info: profile, sdk_type: 'web', version_name: '6.7.0.72556',
      imsdk_version: '4.24.1', min_requirement: {android: '5.3', ios: '5.3'},
      new_min_requirement: {android: '5.3', ios: '5.3'}};
  }
  async function send(message, requestId) {
    if (closed) return;
    if (profile.jid && message.to === profile.jid) { emit({type: 'sendFailed', requestId, peer: message.to, message: '不能向自己发起聊天'}); return; }
    bounded(outgoing, String(message.id), {requestId: requestId, peer: message.to, message: message}, 200);
    try {
      await conn.send(message);
      // A valid status=0 is sufficient for accepted; the ID callback may follow asynchronously.
      emit({type: 'sent', requestId: requestId, peer: message.to, localId: String(message.id)});
    } catch (error) {
      outgoing.delete(String(message.id));
      emit({type: 'sendFailed', requestId: requestId, peer: message.to, message: reason(error)});
    }
    if (outgoing.size > 200) outgoing.delete(outgoing.keys().next().value);
  }
  let connectedOnce = false;
  let deferredHistoryPeer = null;
  async function connected() {
    // SDK can fire onConnected before open() has committed its token context.
    // The successful open continuation starts the initial REST work.
    if (closed || connectedOnce || loginPending) return;
    connectedOnce = true;
    const generation = ++connectionGeneration;
    emit({type: 'connected'});
    try {
      let ids;
      try {
        const result = await conn.getServerConversations({pageSize: 50});
        ids = (result?.data?.conversations || []).filter(item => item.conversationType === 'singleChat').map(item => item.conversationId);
      } catch (_) {
        const result = await conn.getConversationlist({pageNum: 1, pageSize: 50});
        ids = (result?.data?.channel_infos || []).map(item => item.channel_id);
      }
      if (!closed && generation === connectionGeneration) emit({type: 'conversations', ids});
    } catch (error) { emit({type: 'conversationError', message: reason(error)}); }
    if (!closed && generation === connectionGeneration && deferredHistoryPeer) {
      const peer = deferredHistoryPeer;
      deferredHistoryPeer = null;
      if (peer === activePeer) void window.ecjtuChat.history(peer);
    }
  }
  let loginPromise = null;
  let loginPending = false;
  window.ecjtuChat = {
    profile: function (value) {
      // Do not copy the official user_info wholesale: it also contains authentication material.
      profile = {};
      ['user_id', 'jid', 'name', 'head'].forEach(function (key) {
        if (typeof value[key] === 'string') profile[key] = value[key];
      });
    },
    login: async function (identity) {
      nativeMedia = identity.nativeMedia === true;
      if (loginPromise) return loginPromise;
      if (conn.isOpened && conn.isOpened()) { connected(); return; }
      loginPending = true;
      loginPromise = (async function () {
        try {
          await conn.open({user: identity.jid, pwd: identity.password});
          if (closed) return;
          loginPending = false;
          await connected();
        } catch (error) { if (!closed) connectionError(error); }
      })();
      try { await loginPromise; } finally { loginPromise = null; loginPending = false; }
    },
    select: function (peer) {
      if (activePeer !== peer) mediaQueue.clear();
      activePeer = peer;
      if (deferredHistoryPeer !== peer) deferredHistoryPeer = null;
    },
    history: async function (peer) {
      if (activePeer !== peer) mediaQueue.clear();
      activePeer = peer;
      // A different selected contact does not invalidate this contact's cache.
      if (closed) return;
      if (!connectedOnce || loginPending) {
        deferredHistoryPeer = peer;
        return;
      }
      if (historyRequests.has(peer)) return;
      const request = {generation: connectionGeneration};
      historyRequests.set(peer, request);
      let timeout;
      try {
        const result = await Promise.race([
          conn.getHistoryMessages({targetId: peer, chatType: 'singleChat', pageSize: 30}),
          new Promise((_, reject) => { timeout = setTimeout(() => reject(new Error('聊天记录读取超时，请重新打开会话重试')), 120000); })
        ]);
        if (closed || request.generation !== connectionGeneration || historyRequests.get(peer) !== request) return;
        const items = result && result.messages || [];
        items.sort(function (a, b) { return Number(a.time || 0) - Number(b.time || 0); });
        items.forEach(retainImage);
        emit({type: 'history', peer: peer, messages: items.map(normalized)});
      } catch (error) {
        if (!closed && request.generation === connectionGeneration && historyRequests.get(peer) === request) {
          emit({type: 'historyError', peer: peer, message: reason(error)});
        }
      } finally {
        clearTimeout(timeout);
        if (historyRequests.get(peer) === request) historyRequests.delete(peer);
      }
    },
    leave: function () { activePeer = ''; mediaQueue.clear(); },
    visibility: function (value) { visible = value === true; if (!visible) mediaQueue.clear(); },
    read: function (peer, id) { read({from: peer, id: String(id)}); },
    media: function (id, time, peer) {
      if (closed || !visible || !activePeer || recalledIds.has(id)) return;
      if (peer && peer !== activePeer) return;
      const message = attachments.get(id);
      if (message) media(message);
      else if (Number.isSafeInteger(time) && time > 0) media({id: id, time: time, lookupPeer: activePeer});
      else emit({type: 'mediaError', id: id});
    },
    send: async function (peer, text, requestId) {
      await send(websdk.message.create({chatType: 'singleChat', type: 'txt', to: peer, msg: text, ext: ext()}), requestId);
    },
    sendImage: async function (peer, base64, filename, requestId) {
      let objectUrl;
      try {
        const bytes = Uint8Array.from(atob(base64), function (c) { return c.charCodeAt(0); });
        if (!bytes.length || bytes.length > 20 * 1024 * 1024) throw new Error('图片大小无效');
        const suffix = String(filename || '').split('.').pop().toLowerCase();
        const mime = {png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', webp: 'image/webp'}[suffix];
        if (!mime) throw new Error('图片格式无效');
        const file = new File([bytes], filename, {type: mime});
        objectUrl = URL.createObjectURL(file);
        const image = new Image();
        image.src = objectUrl;
        await image.decode();
        const message = websdk.message.create({type: 'img', chatType: 'singleChat', to: peer,
          file: {data: file, filename: filename, filetype: mime, url: objectUrl},
          width: image.naturalWidth, height: image.naturalHeight,
          isOriginalImage: true, file_length: file.size, ext: ext()});
        await send(message, requestId);
      } catch (error) { emit({type: 'sendFailed', requestId: requestId, peer: peer, message: reason(error)}); }
      finally { if (objectUrl) URL.revokeObjectURL(objectUrl); }
    },
    close: function () {
      closed = true; visible = false; activePeer = ''; ++connectionGeneration; historyRequests.clear();
      mediaTimers.forEach(clearTimeout); mediaTimers.clear();
      outgoing.clear(); attachments.clear(); mediaLoading.clear(); mediaQueue.clear(); imageLookups.clear(); pendingReceipts.clear();
      readIds.clear(); readingIds.clear(); receivedIds.clear(); recalledIds.clear();
      profile = {}; conn.close();
    }
  };
})();
