import 'dart:ui';

bool tabHasLeftTitleRow(Offset pointer, Rect titleRow) =>
    !titleRow.inflate(15).contains(pointer);

Uri tabTransferUri(Uri? current, Uri initial) =>
    current != null && (current.scheme == 'http' || current.scheme == 'https')
    ? current
    : initial;
