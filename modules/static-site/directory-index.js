// Asks S3 for a page's own file: /about and /about/ are both about/index.html. A path whose last part has a dot is a
// file and is left alone. The address the visitor sees doesn't change.
function handler(event) {
  var request = event.request;
  var last = request.uri.slice(request.uri.lastIndexOf('/') + 1);
  if (last === '') {
    request.uri += 'index.html';
  } else if (last.indexOf('.') === -1) {
    request.uri += '/index.html';
  }
  return request;
}
