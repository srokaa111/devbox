FROM node:24-alpine

WORKDIR /app
COPY server.js ./

USER node
ENV BIND_ADDRESS=0.0.0.0
EXPOSE 3000

CMD ["node", "server.js"]
