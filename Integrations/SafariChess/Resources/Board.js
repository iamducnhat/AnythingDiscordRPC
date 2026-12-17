(() => {
    "use strict";

    if (window !== window.top || location.protocol !== "https:" ||
        !["chess.com", "www.chess.com"].includes(location.hostname) ||
        typeof safari === "undefined" || !safari.extension) {
        return;
    }

    const boardSelector = "wc-chess-board, chess-board, .board[id^='board-']";
    const sampleInterval = 1000;
    const refreshInterval = 4000;
    let lastPosition;
    let lastSentAt = 0;

    function isVisible(element, mustIntersectViewport = true) {
        const rect = element.getBoundingClientRect();
        const style = window.getComputedStyle(element);
        const intersectsViewport = rect.right > 0 && rect.bottom > 0 &&
            rect.left < window.innerWidth && rect.top < window.innerHeight;
        return rect.width > 0 && rect.height > 0 &&
            (!mustIntersectViewport || intersectsViewport) &&
            style.visibility === "visible" && style.display !== "none" && Number(style.opacity) > 0;
    }

    function mainBoard() {
        let board = null;
        let area = 0;
        for (const candidate of document.querySelectorAll(boardSelector)) {
            const { width, height } = candidate.getBoundingClientRect();
            if (width >= 96 && height >= 96 && width * height > area && isVisible(candidate)) {
                board = candidate;
                area = width * height;
            }
        }
        return board;
    }

    function piecePlacement(board) {
        const squares = Array.from({ length: 8 }, () => Array(8).fill(null));
        let whiteKing = false;
        let blackKing = false;
        for (const piece of board.querySelectorAll(".piece")) {
            if (piece.closest(boardSelector) !== board || !isVisible(piece, false) ||
                piece.classList.contains("ghost") || piece.classList.contains("premove")) {
                continue;
            }
            const classes = Array.from(piece.classList);
            const code = classes.find(name => /^[wb][pnbrqk]$/.test(name));
            const square = classes.find(name => /^square-[1-8][1-8]$/.test(name));
            if (!code || !square || piece.classList.contains("dragging")) {
                return null;
            }

            const file = Number(square[7]) - 1;
            const rank = 8 - Number(square[8]);
            if (squares[rank][file] !== null) {
                return null;
            }
            squares[rank][file] = code[0] === "w" ? code[1].toUpperCase() : code[1];
            whiteKing ||= code === "wk";
            blackKing ||= code === "bk";
        }
        if (!whiteKing || !blackKing) {
            return null;
        }

        return squares.map(rank => rank.map(piece => piece ?? ".").join("")
            .replace(/\.+/g, empty => String(empty.length))).join("/");
    }

    function reportBoard() {
        if (document.visibilityState !== "visible") {
            return;
        }

        const board = mainBoard();
        const position = board ? piecePlacement(board) : null;
        if (board && position === null) {
            // A navigation or a moving piece can temporarily leave the board incomplete.
            return;
        }

        const now = Date.now();
        if (position !== lastPosition || (position !== null && now - lastSentAt >= refreshInterval)) {
            safari.extension.dispatchMessage("board", { visible: true, position });
            lastPosition = position;
            lastSentAt = now;
        }
    }

    document.addEventListener("visibilitychange", reportBoard);
    window.addEventListener("pageshow", reportBoard);
    window.setInterval(reportBoard, sampleInterval);
    reportBoard();
})();
